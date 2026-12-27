import 'dart:async';

import 'package:uuid/uuid.dart';

import '../tts_queue_item.dart';
import 'tts_synthesizer.dart';
import '../../../../core/models/avatar_cue.dart';
import '../../../../core/models/voice_effect.dart';
import '../../../../core/services/audio/interruption_service.dart';
import '../../../../core/services/audio/voice_effects_service.dart';
import '../../../../core/utils/logger.dart';

/// Manages queue of TTS generation and playback
class TtsQueueService {
  final TtsSynthesizer _ttsSynthesizer;
  final InterruptionService _interruptionService;
  final VoiceEffectsService _voiceEffectsService;
  final List<TtsQueueItem> _queue = <TtsQueueItem>[];
  final StreamController<String> _audioController =
      StreamController<String>.broadcast();
  final StreamController<List<AvatarCue>> _cueOnlyController =
      StreamController<List<AvatarCue>>.broadcast();
  final StreamController<String> _failedTextController =
      StreamController<String>.broadcast();
  final StreamController<void> _drainedController =
      StreamController<void>.broadcast();

  /// Cues of completed items, keyed by audio path, until consumed by the
  /// playback side (they must fire exactly when that audio starts).
  final Map<String, List<AvatarCue>> _cuesByPath = <String, List<AvatarCue>>{};

  /// Sentence text of completed items, keyed by audio path, until consumed
  /// by the playback side (shown as a live caption while it plays).
  final Map<String, String> _textByPath = <String, String>{};

  /// Language of each parked sentence, keyed by audio path, dropped with its
  /// text (the speech analysis reads it ahead of playback).
  final Map<String, String> _languageByPath = <String, String>{};

  /// Dry WAV of each parked sentence whose voice effect wrote a processed
  /// copy, keyed by the played (processed) path, dropped with its text.
  final Map<String, String> _dryPathByPath = <String, String>{};
  final Uuid _uuid = const Uuid();

  bool _isProcessing = false;
  bool _isPaused = false;

  /// Incremented by [clear]; in-flight [_processNext] runs capture it and
  /// give up after each await if it changed, so a stale sentence synthesized
  /// during an interruption is never emitted and never touches the queue of
  /// the reply that came after.
  int _epoch = 0;
  StreamSubscription<dynamic>? _interruptionSubscription;

  TtsQueueService({
    required TtsSynthesizer ttsSynthesizer,
    required InterruptionService interruptionService,
    required VoiceEffectsService voiceEffectsService,
  }) : _ttsSynthesizer = ttsSynthesizer,
       _interruptionService = interruptionService,
       _voiceEffectsService = voiceEffectsService {
    // Listen to interruptions
    _interruptionSubscription = _interruptionService.interruptionStream.listen(
      (_) => _handleInterruption(),
    );
  }

  /// Stream of generated audio paths ready for playback
  Stream<String> get audioStream => _audioController.stream;

  /// Cues of items that give no audio (no speakable text, or a failed
  /// synthesis), emitted when the item is reached in the synthesis queue:
  /// the sentences before it may still be waiting to be played.
  Stream<List<AvatarCue>> get cueOnlyStream => _cueOnlyController.stream;

  /// Text of items whose synthesis failed, so Home can still display the
  /// answer as a caption instead of leaving the reply silent and invisible.
  Stream<String> get failedTextStream => _failedTextController.stream;

  /// Fires each time the queue runs out of speech: the last item failed to
  /// synthesize or carried only cues, or the playback side took the last
  /// parked sentence ([consumeText]). Then [hasPendingSpeech] is false.
  Stream<void> get drained => _drainedController.stream;

  /// Whether speech is still on its way: an item queued or synthesizing,
  /// or synthesized audio whose playback has not started yet (its text is
  /// parked until [consumeText]).
  bool get hasPendingSpeech =>
      _queue.isNotEmpty || _isProcessing || _textByPath.isNotEmpty;

  void _notifyIfDrained() {
    if (!hasPendingSpeech && !_drainedController.isClosed) {
      _drainedController.add(null);
    }
  }

  /// Consumes the cues embedded in the item whose audio path is
  /// [audioPath]; empty when the item carried none. Consumed cues are
  /// removed so they fire exactly once.
  List<AvatarCue> consumeCues(String audioPath) =>
      _cuesByPath.remove(audioPath) ?? const <AvatarCue>[];

  /// Consumes the sentence text of the item whose audio path is
  /// [audioPath]; null when unknown or already consumed. Removed on read so
  /// the map never outlives playback.
  String? consumeText(String audioPath) {
    final String? text = _textByPath.remove(audioPath);
    _languageByPath.remove(audioPath);
    _dryPathByPath.remove(audioPath);
    if (text != null) _notifyIfDrained();
    return text;
  }

  /// The sentence text of the item whose audio path is [audioPath], without
  /// consuming it (the speech analysis reads it ahead of playback); null
  /// when unknown or already consumed.
  String? peekText(String audioPath) => _textByPath[audioPath];

  /// The language (as enqueued, e.g. `en` or `fr`) of the item whose audio
  /// path is [audioPath], without consuming it; null when unknown or already
  /// consumed.
  String? peekLanguage(String audioPath) => _languageByPath[audioPath];

  /// The file the speech analysis reads for the item played from
  /// [audioPath], without consuming it: the dry WAV when a voice effect
  /// wrote a processed copy (lip-sync follows the clean voice), else
  /// [audioPath] itself (also once consumed).
  String peekAnalysisPath(String audioPath) =>
      _dryPathByPath[audioPath] ?? audioPath;

  /// Deletes a played audio file (scratch cleanup; the synthesizer owns the
  /// IO). Safe to call for a path that no longer exists.
  Future<void> deleteAudio(String path) => _ttsSynthesizer.delete(path);

  /// Current queue state (for debugging/monitoring)
  List<TtsQueueItem> get queue => List<TtsQueueItem>.unmodifiable(_queue);

  /// Whether queue is currently processing
  bool get isProcessing => _isProcessing;

  /// Add a sentence to the TTS queue
  Future<void> enqueue({
    required String text,
    required String language,
    required VoiceEffect voiceEffect,
    TtsPriority priority = TtsPriority.normal,
    List<AvatarCue> cues = const <AvatarCue>[],
  }) async {
    // Skip empty text
    if (text.trim().isEmpty && cues.isEmpty) return;

    final TtsQueueItem item = TtsQueueItem(
      id: _uuid.v4(),
      text: text.trim(),
      language: language,
      voiceEffect: voiceEffect,
      priority: priority,
      isProcessing: false,
      isCompleted: false,
      cues: cues,
    );

    // Insert in priority order
    _insertInPriorityOrder(item);

    AppLogger.debug(
      'Enqueued TTS item (length=${item.text.length}, queue size: ${_queue.length})',
      tag: 'TtsQueueService',
    );

    // Start processing if not already running
    if (!_isProcessing && !_isPaused) {
      _processNext();
    }
  }

  /// Clear all pending items
  void clear() {
    _epoch++;
    _queue.clear();
    _cuesByPath.clear();
    _textByPath.clear();
    _languageByPath.clear();
    _dryPathByPath.clear();
    _isProcessing = false;
    AppLogger.debug('TTS queue cleared', tag: 'TtsQueueService');
  }

  /// Handle interruption by clearing queue and stopping processing
  void _handleInterruption() {
    AppLogger.debug(
      'TTS queue interrupted, clearing queue',
      tag: 'TtsQueueService',
    );
    clear();
  }

  /// Pause processing (doesn't clear queue). A sentence already being
  /// synthesized still finishes.
  void setPaused(bool paused) {
    _isPaused = paused;
    if (!paused) {
      _processNext();
    }
  }

  void _insertInPriorityOrder(TtsQueueItem item) {
    // Before the first item of lower priority: equals keep the order they
    // were enqueued in, whatever the clock says.
    int insertIndex = _queue.length;

    for (int i = 0; i < _queue.length; i++) {
      if (item.priority.index > _queue[i].priority.index) {
        insertIndex = i;
        break;
      }
    }

    _queue.insert(insertIndex, item);
  }

  Future<void> _processNext() async {
    if (_isProcessing || _isPaused || _queue.isEmpty) return;

    _isProcessing = true;
    final int epoch = _epoch;
    // Once [clear] ran, the queue and [_isProcessing] belong to a newer run:
    // this one must leave both alone.
    bool cleared() => epoch != _epoch;

    final TtsQueueItem item = _queue.first;

    // Cue-only item (no speakable text): nothing to synthesize or play;
    // hand its cues to the playback side immediately and carry on.
    if (item.text.isEmpty) {
      if (item.cues.isNotEmpty) {
        _cueOnlyController.add(item.cues);
      }
      await _finishItem(item);
      return;
    }

    // Mark as processing
    _queue[0] = item.copyWith(isProcessing: true);

    try {
      AppLogger.debug(
        'Generating TTS (length=${item.text.length})',
        tag: 'TtsQueueService',
      );

      // Generate the dry audio (the synthesizers ignore the voice effect).
      final String rawAudioPath = await _ttsSynthesizer.synthesize(
        text: item.text,
        language: item.language,
        voiceEffect: item.voiceEffect,
      );
      if (cleared()) {
        _discardAudio(rawAudioPath);
        return;
      }

      // The costume's voice effect, written to a processed copy (the raw
      // path itself when there is none or it failed).
      final String processedAudioPath = await _voiceEffectsService
          .applyVoiceEffects(rawAudioPath, item.voiceEffect);
      if (cleared()) {
        _discardAudio(processedAudioPath);
        return;
      }

      // The cues fire when this audio starts playing; park them for the
      // playback side to consume.
      if (item.cues.isNotEmpty) {
        _cuesByPath[processedAudioPath] = item.cues;
      }
      _textByPath[processedAudioPath] = item.text;
      _languageByPath[processedAudioPath] = item.language;
      if (processedAudioPath != rawAudioPath) {
        _dryPathByPath[processedAudioPath] = rawAudioPath;
      }

      // Emit to stream for playback
      _audioController.add(processedAudioPath);

      AppLogger.debug(
        'TTS generated successfully: $processedAudioPath',
        tag: 'TtsQueueService',
      );
    } catch (e) {
      if (cleared()) {
        AppLogger.debug(
          'Synthesis of a cleared sentence failed (${e.runtimeType})',
          tag: 'TtsQueueService',
          error: e,
        );
        return;
      }
      AppLogger.error(
        'Failed to generate TTS (length=${item.text.length})',
        tag: 'TtsQueueService',
        error: e,
      );
      // The sentence is not heard, but its gestures and scene events stay,
      // and its text goes out so Home can show it as a caption.
      if (item.cues.isNotEmpty) {
        _cueOnlyController.add(item.cues);
      }
      if (item.text.isNotEmpty) {
        _failedTextController.add(item.text);
      }
    }
    await _finishItem(item);
  }

  /// Takes [item] off the queue (played, failed or cue-only) and goes on
  /// with the next one. By id: an item of higher priority may have been
  /// inserted before it meanwhile.
  Future<void> _finishItem(TtsQueueItem item) async {
    _queue.removeWhere((TtsQueueItem queued) => queued.id == item.id);
    _isProcessing = false;
    if (_queue.isNotEmpty && !_isPaused) {
      await _processNext();
    } else {
      // An item without audio may have been the last thing left to say.
      _notifyIfDrained();
    }
  }

  /// Deletes the audio of a sentence cleared while it was synthesized:
  /// nobody will play it, and nobody else knows its path.
  void _discardAudio(String path) {
    unawaited(
      _ttsSynthesizer.delete(path).catchError((Object e) {
        AppLogger.debug(
          'Could not delete the audio of a cleared sentence (${e.runtimeType})',
          tag: 'TtsQueueService',
          error: e,
        );
      }),
    );
  }

  /// Dispose resources
  void dispose() {
    _interruptionSubscription?.cancel();
    _epoch++;
    _audioController.close();
    _cueOnlyController.close();
    _failedTextController.close();
    _drainedController.close();
  }
}
