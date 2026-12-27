import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/avatar_cue.dart';
import '../../../../core/models/failure.dart';
import '../../../../core/models/performance/speech_timeline.dart';
import '../../../../core/models/performance/viseme.dart';
import '../../../../core/services/audio/audio_amplitude_service.dart';
import '../../../../core/services/audio/interruption_service.dart';
import '../../../../core/services/audio/audio_player_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/utils/platform_utils.dart';
import '../../../sound/sound.dart';
import '../../../talking/talking.dart';
import '../../domain/services/waiting_sentences_cache_datasource.dart';
import 'chat_tts_state.dart';

/// Cubit responsible for managing TTS audio state
///
/// Handles:
/// - TTS audio queue state
/// - Audio amplitude extraction
/// - TTS audio playback
/// - TTS stream subscriptions
class ChatTtsCubit extends Cubit<ChatTtsState> {
  ChatTtsCubit({
    required TtsQueueService ttsQueueManager,
    required AudioAmplitudeService audioAmplitudeService,
    required AudioPlayerService audioPlayerService,
    required InterruptionService interruptionService,
    required TtsPlaybackService ttsPlaybackService,
    Duration speechPreroll = defaultSpeechPreroll,
  }) : _ttsQueueManager = ttsQueueManager,
       _speechPreroll = speechPreroll,
       _audioAmplitudeService = audioAmplitudeService,
       _audioPlayerService = audioPlayerService,
       _interruptionService = interruptionService,
       _ttsPlaybackService = ttsPlaybackService,
       super(ChatTtsState.initial()) {
    _subscribeToTtsStream();
    _subscribeToCueOnlyItems();
    _subscribeToFailedText();
    _subscribeToInterruptions();
  }

  final TtsQueueService _ttsQueueManager;
  final AudioAmplitudeService _audioAmplitudeService;
  final AudioPlayerService _audioPlayerService;
  final InterruptionService _interruptionService;
  final TtsPlaybackService _ttsPlaybackService;
  StreamSubscription<String>? _ttsAudioSubscription;
  StreamSubscription<List<AvatarCue>>? _cueOnlySubscription;
  StreamSubscription<String>? _failedTextSubscription;
  StreamSubscription<void>? _interruptionSubscription;
  final List<String> _pendingPlaybackQueue = <String>[];
  bool _isPlayingFromQueue = false;

  /// The sentence the playback loop is on, from its breath to its end.
  String? _playingFromQueue;

  /// Cues without audio, by the sentence they follow.
  final Map<String, List<AvatarCue>> _cuesAfter = <String, List<AvatarCue>>{};

  /// Caption text whose synthesis failed, by the sentence it follows.
  final Map<String, List<String>> _textAfter = <String, List<String>>{};
  Completer<void>? _currentPlaybackStopSignal;

  /// Amplitude extraction started as soon as a TTS file arrives, so the
  /// decode overlaps with the previous sentence's playback instead of
  /// blocking the transition. Entries are removed once played / cancelled.
  final Map<String, Future<List<int>>> _amplitudeFutures =
      <String, Future<List<int>>>{};

  /// Speech analysis (visemes + prosody), prefetched on arrival like the
  /// amplitudes. Never fails: an error resolves to null.
  final Map<String, Future<SpeechTimeline?>> _timelineFutures =
      <String, Future<SpeechTimeline?>>{};

  /// The first sounding viseme of each analysis that has finished, for the
  /// pre-roll (the lips stay parted into the voice unless it opens on a lip
  /// closure).
  final Map<String, Viseme> _onsets = <String, Viseme>{};

  /// Longest a sentence waits for its speech analysis after its breath (the
  /// pre-roll); past it the sentence plays with no timeline (the amplitude
  /// fallback).
  static const Duration timelineWait = Duration(milliseconds: 150);

  /// Longest a sentence waits for its loudness (a small local file: only a
  /// read that hangs takes that long).
  static const Duration amplitudesWait = Duration(seconds: 3);

  /// Time between announcing a sentence and playing it: the avatar draws a
  /// breath before speaking (at 350 ms, an eased inhale rather than a gasp). The audio of every
  /// sentence starts this long after it is ready to play.
  static const Duration defaultSpeechPreroll = Duration(milliseconds: 350);

  /// Safety net for a lost playback completion (a platform glitch): past the
  /// audio's own length plus this margin, the sentence ends whether the
  /// player reported it or not. Without it one lost event would hang the
  /// playback loop forever and silence every reply after it, until an
  /// interruption.
  static const Duration playbackCompletionMargin = Duration(seconds: 5);

  /// Shortest completion watch when neither the player's duration nor the
  /// amplitude frames say how long the audio is.
  static const Duration playbackCompletionFloor = Duration(seconds: 3);

  final Duration _speechPreroll;

  /// Incremented by every interruption: a sentence waiting out its pre-roll
  /// does not start after an interrupt.
  int _generation = 0;

  /// Subscribe to TTS audio stream to play audio and extract amplitudes
  void _subscribeToTtsStream() {
    _ttsAudioSubscription?.cancel();
    AppLogger.debug('Subscribing to TTS audio stream', tag: 'ChatTtsCubit');
    _ttsAudioSubscription = _ttsQueueManager.audioStream.listen(
      (String audioPath) {
        AppLogger.debug(
          'Received TTS audio path: $audioPath',
          tag: 'ChatTtsCubit',
        );
        _enqueueForPlayback(audioPath);
      },
      onError: (Object e) {
        AppLogger.error(
          'TTS audio stream error',
          tag: 'ChatTtsCubit',
          error: e,
        );
      },
    );
  }

  /// Cue-only items never emit audio. Synthesis runs ahead of playback, so
  /// their cues wait for the end of the last sentence before them; with
  /// nothing left to play they fire at once.
  void _subscribeToCueOnlyItems() {
    _cueOnlySubscription?.cancel();
    _cueOnlySubscription = _ttsQueueManager.cueOnlyStream.listen((
      List<AvatarCue> cues,
    ) {
      final String? before =
          _pendingPlaybackQueue.lastOrNull ?? _playingFromQueue;
      if (before == null) {
        _ttsPlaybackService.fireCues(cues);
      } else {
        _cuesAfter.putIfAbsent(before, () => <AvatarCue>[]).addAll(cues);
      }
    });
  }

  /// Text whose synthesis failed is shown as a caption after the last
  /// preceding sentence finishes, or immediately when nothing is playing.
  void _subscribeToFailedText() {
    _failedTextSubscription?.cancel();
    _failedTextSubscription = _ttsQueueManager.failedTextStream.listen((
      String text,
    ) {
      if (isClosed || text.trim().isEmpty) return;
      final String? before =
          _pendingPlaybackQueue.lastOrNull ?? _playingFromQueue;
      if (before == null) {
        _ttsPlaybackService.showCaption(text);
      } else {
        _textAfter.putIfAbsent(before, () => <String>[]).add(text);
      }
    });
  }

  void _subscribeToInterruptions() {
    _interruptionSubscription?.cancel();
    _interruptionSubscription = _interruptionService.interruptionStream.listen((
      _,
    ) async {
      AppLogger.debug('Interrupting active TTS playback', tag: 'ChatTtsCubit');
      _generation++;
      // Nobody else will delete the sentences that never got their turn.
      _pendingPlaybackQueue
        ..forEach(
          (String path) => unawaited(_ttsQueueManager.deleteAudio(path)),
        )
        ..clear();
      _cuesAfter.clear();
      _textAfter.clear();
      _playingFromQueue = null;
      _amplitudeFutures.clear();
      _timelineFutures.clear();
      _onsets.clear();
      clearAudioPaths();
      if (!(_currentPlaybackStopSignal?.isCompleted ?? true)) {
        _currentPlaybackStopSignal!.complete();
      }
      // Stop the mouth animation first: while the player stop is awaited, a
      // resync would read position 0 and restart the mouth.
      _ttsPlaybackService.cancelAnimation();
      await _audioPlayerService.stop();
      await _ttsPlaybackService.interrupt();
    });
  }

  void _enqueueForPlayback(String audioPath) {
    _pendingPlaybackQueue.add(audioPath);

    if (_isPlayingFromQueue) {
      // Next sentence: start decoding it while the current one plays.
      unawaited(_audioPlayerService.preload(audioPath));
    }

    // Kick off amplitude extraction immediately so it overlaps with the
    // currently playing sentence. Future.sync routes synchronous throws into
    // the future so the playback path's error handling covers them.
    _amplitudeFutures.putIfAbsent(audioPath, () {
      return Future<List<int>>(
        () => _audioAmplitudeService.extractAmplitudes(audioPath),
      );
    });

    // Same for the speech analysis (off the UI isolate). The sentence text
    // and its language are parked in the queue until playback consumes
    // them: peek, not consume. A voice-effect sentence is analysed from its
    // dry WAV (the visemes follow the clean voice); the future stays keyed
    // by the played path.
    _timelineFutures.putIfAbsent(
      audioPath,
      () =>
          Future<SpeechTimeline?>(
            () => _audioAmplitudeService.analyzeSpeech(
              _ttsQueueManager.peekAnalysisPath(audioPath),
              text: _ttsQueueManager.peekText(audioPath),
              language: _ttsQueueManager.peekLanguage(audioPath) ?? 'en',
            ),
          ).then<SpeechTimeline?>(
            (SpeechTimeline? timeline) {
              final Viseme? onset = _onsetOf(timeline);
              if (onset != null) {
                _onsets[audioPath] = onset;
              }
              return timeline;
            },
            onError: (Object e) {
              AppLogger.error(
                'Speech analysis failed for $audioPath',
                tag: 'ChatTtsCubit',
                error: e,
              );
              return null;
            },
          ),
    );

    if (_isPlayingFromQueue) {
      return;
    }

    unawaited(_processPlaybackQueue());
  }

  Future<void> _processPlaybackQueue() async {
    if (_isPlayingFromQueue) {
      return;
    }

    _isPlayingFromQueue = true;
    try {
      while (_pendingPlaybackQueue.isNotEmpty) {
        final String nextAudioPath = _pendingPlaybackQueue.removeAt(0);
        _playingFromQueue = nextAudioPath;
        await _playAndExtractAmplitudes(nextAudioPath);
        // An interruption emptied the map: nothing fires after it.
        final List<AvatarCue>? cues = _cuesAfter.remove(nextAudioPath);
        if (cues != null && !isClosed) {
          _ttsPlaybackService.fireCues(cues);
        }
        final List<String>? failedTexts = _textAfter.remove(nextAudioPath);
        if (failedTexts != null && !isClosed) {
          for (final String text in failedTexts) {
            _ttsPlaybackService.showCaption(text);
          }
        }
      }
    } finally {
      _playingFromQueue = null;
      _isPlayingFromQueue = false;
      if (_pendingPlaybackQueue.isNotEmpty) {
        unawaited(_processPlaybackQueue());
      }
    }
  }

  /// Play audio and extract amplitudes
  Future<void> _playAndExtractAmplitudes(String audioPath) async {
    // An interrupt during any await below drops this sentence instead of
    // playing it after the user stopped the speech.
    final int generation = _generation;
    bool interrupted() => isClosed || generation != _generation;
    // It exists before the first await: an interruption while the loudness is
    // read or the player loads must end this sentence, not leave the loop
    // waiting.
    final Completer<void> stopSignal = Completer<void>();
    _currentPlaybackStopSignal = stopSignal;
    try {
      AppLogger.debug(
        'Starting TTS playback for $audioPath',
        tag: 'ChatTtsCubit',
      );

      // 1. Amplitudes were prefetched on arrival; await them here so
      // lip-sync stays aligned (extract-before-play contract preserved). A
      // read that hangs is given up: the sentence plays without them.
      final List<int> amplitudes = await Future.any(<Future<List<int>>>[
        _amplitudeFutures.putIfAbsent(
          audioPath,
          () => _audioAmplitudeService.extractAmplitudes(audioPath),
        ),
        stopSignal.future.then((_) => const <int>[]),
      ]).timeout(amplitudesWait, onTimeout: () => const <int>[]);
      AppLogger.debug(
        'Extracted ${amplitudes.length} amplitudes for $audioPath',
        tag: 'ChatTtsCubit',
      );

      if (interrupted()) {
        _dropUnplayed(audioPath);
        return;
      }
      // The analysis normally finished during the previous sentence; a slow
      // one never holds the audio back more than [timelineWait] past the
      // breath before speaking, which it may use whole (the first sentence
      // has nothing else to overlap with).
      // The budget (pre-roll + [timelineWait]) starts now, with the breath.
      bool analysisLate = false;
      final Future<SpeechTimeline?>? pendingTimeline = _timelineFutures.remove(
        audioPath,
      );
      final Future<SpeechTimeline?>? budgeted = pendingTimeline?.timeout(
        _speechPreroll + timelineWait,
        onTimeout: () {
          AppLogger.debug(
            'Speech analysis not ready for $audioPath, using amplitudes',
            tag: 'ChatTtsCubit',
          );
          analysisLate = true;
          return null;
        },
      );
      if (_speechPreroll > Duration.zero) {
        _ttsPlaybackService.announceSpeech(
          _speechPreroll,
          onset: _onsets.remove(audioPath),
        );
        await Future<void>.delayed(_speechPreroll);
      }
      final SpeechTimeline? timeline = await budgeted;
      if (interrupted()) {
        _dropUnplayed(audioPath);
        return;
      }

      // 2. Add to state for history
      final List<Map<String, dynamic>> currentList =
          List<Map<String, dynamic>>.from(state.audioPathsWaitingSentences);
      currentList.add(<String, dynamic>{
        'audioPath': audioPath,
        'amplitudes': amplitudes,
      });
      emit(state.copyWith(audioPathsWaitingSentences: currentList));

      // 3. Play the audio and get its duration.
      final Duration audioDuration = await _audioPlayerService.play(audioPath);
      if (interrupted()) {
        _dropUnplayed(audioPath);
        removeWaitingSentence(audioPath);
        return;
      }
      AppLogger.debug(
        'Audio duration: ${audioDuration.inMilliseconds}ms, amplitudes: ${amplitudes.length}',
        tag: 'ChatTtsCubit',
      );

      // 4. Trigger the animation via the playback service
      // TalkingCubit handles mouth state updates via the service's event stream
      _ttsPlaybackService.startAmplitudeAnimation(
        audioPath,
        amplitudes,
        audioDuration,
        // Consumed exactly once, here, when this audio starts playing.
        cues: _ttsQueueManager.consumeCues(audioPath),
        caption: _ttsQueueManager.consumeText(audioPath),
        timeline: timeline,
      );

      // 5. Wait for playback completion OR interruption before processing next.
      // A late analysis joins the sentence the moment it lands, if this
      // sentence still plays. (The playback service checks the same, for the
      // sentence that gave way to the next one.)
      bool sentenceOver = false;
      if (analysisLate && pendingTimeline != null) {
        unawaited(
          pendingTimeline.then((SpeechTimeline? late) {
            if (late == null || sentenceOver || interrupted()) {
              return;
            }
            _ttsPlaybackService.replaceTimeline(audioPath, late);
          }),
        );
      }
      // The completion watch budget: the audio's own length as far as
      // anything knows it — the player's duration, the amplitude frames
      // (they were read from the file itself) and a floor for when both
      // failed.
      final Duration completionBudget = <Duration>[
        audioDuration,
        Duration(
          milliseconds:
              amplitudes.length *
              AudioAmplitudeService.frameDuration.inMilliseconds,
        ),
        playbackCompletionFloor,
      ].reduce((Duration a, Duration b) => a > b ? a : b);
      // A lost completion event must not hang the voice on one sentence
      // forever: past the budget the sentence is over whether the player
      // said so or not.
      bool completionTimedOut = false;
      final Completer<void> completionWatch = Completer<void>();
      // While the app is away the player is held, not lost: the watch stops,
      // and starts over when the sentence goes on.
      final ValueListenable<bool> held = _audioPlayerService.paused;
      Timer? completionTimer;
      void watchCompletion() {
        completionTimer?.cancel();
        completionTimer = held.value
            ? null
            : Timer(completionBudget + playbackCompletionMargin, () {
                completionTimedOut = true;
                completionWatch.complete();
              });
      }

      held.addListener(watchCompletion);
      watchCompletion();
      try {
        await Future.any(<Future<void>>[
          _audioPlayerService.onPlaybackComplete.first,
          stopSignal.future,
          completionWatch.future,
        ]);
      } finally {
        held.removeListener(watchCompletion);
        completionTimer?.cancel();
      }
      sentenceOver = true;

      if (completionTimedOut) {
        AppLogger.warning(
          'No playback completion for $audioPath after '
          '${(completionBudget + playbackCompletionMargin).inMilliseconds} ms,'
          ' ending the sentence and moving on',
          tag: 'ChatTtsCubit',
        );
        // The player may still be producing sound: stop it before the next
        // sentence starts.
        await _audioPlayerService.stop();
      }

      AppLogger.debug('Audio playback completed', tag: 'ChatTtsCubit');
      _amplitudeFutures.remove(audioPath);
      await _ttsPlaybackService
          .stop(); // Return to idle state (also cancels animation)
      if (identical(_currentPlaybackStopSignal, stopSignal)) {
        _currentPlaybackStopSignal = null;
      }
      // The sentence is done: drop its entry so state does not grow for the
      // whole app session (audioPathsWaitingSentences is otherwise never
      // freed).
      removeWaitingSentence(audioPath);
      // Played TTS files are scratch: delete now instead of waiting for the
      // 10-minute sweep.
      unawaited(_ttsQueueManager.deleteAudio(audioPath));
    } catch (e) {
      AppLogger.error(
        'Failed to play/extract amplitudes for $audioPath',
        tag: 'ChatTtsCubit',
        error: e,
      );
      _currentPlaybackStopSignal = null;
      _timelineFutures.remove(audioPath);
      // The sentence is not heard, but its gestures and scene events stay.
      // Its parked caption text goes (no-op if it was already consumed).
      final List<AvatarCue> cues = _ttsQueueManager.consumeCues(audioPath);
      final String? caption = _ttsQueueManager.consumeText(audioPath);
      removeWaitingSentence(audioPath);
      unawaited(_ttsQueueManager.deleteAudio(audioPath));
      await _ttsPlaybackService.stop();
      if (interrupted()) return;
      _ttsPlaybackService.fireCues(cues);
      if (caption != null) {
        _ttsPlaybackService.showCaption(caption);
      }
      emit(
        state.copyWith(
          hasError: true,
          error: TtsFailure('Failed to play audio: $e', e),
        ),
      );
    }
  }

  /// A sentence dropped before it played: its parked text, history entry
  /// and file go.
  void _dropUnplayed(String audioPath) {
    _amplitudeFutures.remove(audioPath);
    _timelineFutures.remove(audioPath);
    _onsets.remove(audioPath);
    _ttsQueueManager.consumeText(audioPath);
    _ttsQueueManager.consumeCues(audioPath);
    unawaited(_ttsQueueManager.deleteAudio(audioPath));
  }

  /// The first viseme of [timeline] that is not silence, if any.
  static Viseme? _onsetOf(SpeechTimeline? timeline) {
    for (final VisemeSpan s in timeline?.visemes ?? const <VisemeSpan>[]) {
      if (s.viseme != Viseme.sil) {
        return s.viseme;
      }
    }
    return null;
  }

  /// Clear the audio paths list (e.g., when starting a new message)
  void clearAudioPaths() {
    if (isClosed) return;
    emit(state.copyWith(audioPathsWaitingSentences: <Map<String, dynamic>>[]));
  }

  /// Remove a sentence from the queue after it has been played
  void removeWaitingSentence(String audioPath) {
    if (isClosed) return;
    final List<Map<String, dynamic>> currentList =
        List<Map<String, dynamic>>.from(state.audioPathsWaitingSentences);
    currentList.removeWhere(
      (Map<String, dynamic> element) => element['audioPath'] == audioPath,
    );
    emit(state.copyWith(audioPathsWaitingSentences: currentList));
  }

  /// Loads waiting sentences from cache for the given language
  ///
  /// On web platforms, this is a no-op since audio caching is not supported.
  Future<void> prepareWaitingSentences(String language) async {
    if (PlatformUtils.checkPlatform() == 'Web') {
      emit(state.copyWith(initializing: false));
      return;
    }

    try {
      final List<Map<String, dynamic>>? cachedSentences =
          await WaitingSentencesCacheDatasource.getWaitingSentencesMap(
            language,
          );

      if (cachedSentences != null) {
        emit(
          state.copyWith(
            audioPathsWaitingSentences: cachedSentences,
            initializing: false,
          ),
        );
      } else {
        emit(state.copyWith(initializing: false));
      }
    } catch (e) {
      AppLogger.error(
        'Failed to load waiting sentences',
        tag: 'ChatTtsCubit',
        error: e,
      );
      emit(state.copyWith(initializing: false));
    }
  }

  @override
  Future<void> close() async {
    _pendingPlaybackQueue.clear();
    _amplitudeFutures.clear();
    _timelineFutures.clear();
    _onsets.clear();
    if (!(_currentPlaybackStopSignal?.isCompleted ?? true)) {
      _currentPlaybackStopSignal!.complete();
    }
    await _ttsAudioSubscription?.cancel();
    await _cueOnlySubscription?.cancel();
    await _failedTextSubscription?.cancel();
    await _interruptionSubscription?.cancel();
    await super.close();
  }
}
