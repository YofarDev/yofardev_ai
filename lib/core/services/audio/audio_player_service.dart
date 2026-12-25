import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import '../../utils/logger.dart';
import 'mix_with_others_context.dart';
import 'new_audio_player.dart';

/// Service for playing audio files
///
/// While the app is away ([setPaused]), the sentence under way holds where it
/// is, one that is still loading waits, and no asset plays. [effectsEnabled]
/// (the sound-effects setting) silences [playAsset], never the voice.
class AudioPlayerService {
  AudioPlayerService({ValueListenable<bool>? effectsEnabled})
    : _effectsEnabled = effectsEnabled {
    effectsEnabled?.addListener(_hushAsset);
  }

  final ValueListenable<bool>? _effectsEnabled;

  final StreamController<void> _playbackCompleteController =
      StreamController<void>.broadcast();
  AudioPlayer? _player;

  /// Idle second player holding the preloaded next sentence's source.
  AudioPlayer? _nextPlayer;
  String? _preloadedPath;

  /// The path the last [preload] is loading or loaded: an older one that
  /// resolves later must not be recorded.
  String? _preloadingPath;

  /// Plays [playAsset]'s one-shot sounds, apart from the sentence players: a
  /// sound effect over speech must not replace the sentence, swallow the
  /// completion the TTS queue waits for, or leave its volume behind.
  AudioPlayer? _assetPlayer;

  /// Counts [playAsset] calls and their cuts: one overtaken while its source
  /// loads never sounds.
  int _assetCall = 0;

  final ValueNotifier<bool> _paused = ValueNotifier<bool>(false);

  /// Completed when a sentence waiting for the app to come back may look
  /// again: the app is back, or the sentence is not wanted any more.
  Completer<void>? _gate;

  /// Whether [_player] was started and neither finished nor was stopped: what
  /// [setPaused] holds and lets go on.
  bool _speaking = false;

  StreamSubscription<void>? _completionSubscription;
  int _playbackGeneration = 0;

  /// Generation of the source currently loaded into [_player]. Completion
  /// events are only forwarded when it matches [_playbackGeneration], so a
  /// stop()/dispose() invalidates pending completions.
  int _sourceGeneration = -1;

  /// Returns the persistent [AudioPlayer], creating it (and its completion
  /// subscription) on first use. Reused across plays so consecutive sentences
  /// don't pay player setup.
  Future<AudioPlayer> _getOrCreatePlayer() async {
    final AudioPlayer? existing = _player;
    if (existing != null) {
      return existing;
    }

    final AudioPlayer player = newAudioPlayer();
    _player = player;
    await player.setReleaseMode(ReleaseMode.stop);
    _listenForCompletion(player);
    return player;
  }

  /// (Re)binds the completion listener to [player]. The subscription is
  /// stored so a player swap in [play] can cancel and rebind it to the
  /// now-active player.
  void _listenForCompletion(AudioPlayer player) {
    _completionSubscription?.cancel();
    _completionSubscription = player.onPlayerComplete.listen((_) {
      if (_sourceGeneration != _playbackGeneration) {
        return;
      }
      _speaking = false;
      _playbackCompleteController.add(null);
    });
  }

  /// Loads [audioPath] into a second idle player so the next [play] skips
  /// the setSource round trip. Safe to call repeatedly; ignored on error.
  Future<void> preload(String audioPath) async {
    if (_preloadedPath == audioPath) {
      return;
    }
    // Snapshot the generation: if stop() invalidates the preload while
    // setSource is in flight, the resolved source must not be recorded.
    final int generation = _playbackGeneration;
    try {
      final AudioPlayer player = (_nextPlayer ??= newAudioPlayer());
      // From here the idle player no longer holds the previous preload: a
      // [play] of that path meanwhile must load it itself.
      _preloadedPath = null;
      _preloadingPath = audioPath;
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(DeviceFileSource(audioPath));
      // Stopped, or another preload took the idle player over.
      if (generation != _playbackGeneration || _preloadingPath != audioPath) {
        return;
      }
      _preloadedPath = audioPath;
    } catch (e) {
      AppLogger.error(
        'Failed to preload audio',
        tag: 'AudioPlayerService',
        error: e,
      );
      _preloadedPath = null;
    }
  }

  /// Whether the app is away and the voice held.
  ValueListenable<bool> get paused => _paused;

  /// The app went away (true: the phone locked, another app is in front) or
  /// came back (false).
  Future<void> setPaused(bool paused) async {
    if (paused == _paused.value) {
      return;
    }
    _paused.value = paused;
    try {
      if (paused) {
        _hushAsset();
        if (_speaking) {
          await _player?.pause();
        }
      } else {
        _openGate();
        if (_speaking) {
          await _player?.resume();
        }
      }
    } catch (e) {
      AppLogger.error(
        'Failed to ${paused ? 'pause' : 'resume'} audio',
        tag: 'AudioPlayerService',
        error: e,
      );
    }
  }

  void _openGate() {
    final Completer<void>? gate = _gate;
    _gate = null;
    gate?.complete();
  }

  /// Starts [player], loaded, once the app is there to be heard; false when
  /// the sentence is [superseded] meanwhile.
  Future<bool> _start(AudioPlayer player, bool Function() superseded) async {
    while (_paused.value && !superseded()) {
      await (_gate ??= Completer<void>()).future;
    }
    if (superseded()) {
      return false;
    }
    _speaking = true;
    await player.resume();
    return true;
  }

  /// Plays the audio file at [audioPath] and returns its duration.
  ///
  /// A [stop] (or another [play]) while the source still loads wins: this
  /// one never starts and returns [Duration.zero]. While the app is away
  /// ([setPaused]) it loads, and starts when the app is back.
  Future<Duration> play(String audioPath) async {
    final int playbackGeneration = ++_playbackGeneration;
    _speaking = false;
    _openGate();
    bool superseded() => playbackGeneration != _playbackGeneration;
    try {
      AppLogger.debug('Playing audio: $audioPath', tag: 'AudioPlayerService');

      // If the requested source is already loaded in the idle second player,
      // swap it in: the setSource round trip already happened during preload.
      if (_preloadedPath == audioPath && _nextPlayer != null) {
        final AudioPlayer ready = _nextPlayer!;
        final AudioPlayer? demoted = _player;
        // Swap before the first await: a [stop] meanwhile must reach the
        // player that is about to start, and a [preload] must not load the
        // sentence after it into this one.
        _player = ready;
        _nextPlayer = null;
        _preloadedPath = null;
        // The swapped-in player is now the active one: its generation must
        // match the just-captured playbackGeneration so its completion is
        // forwarded, and the completion subscription must listen on it.
        _sourceGeneration = playbackGeneration;
        _listenForCompletion(ready);
        // The demoted player has no subscription left (cancelled inside
        // _listenForCompletion before this point) and no field referencing
        // it; dispose it or its native resources leak per sentence swap.
        if (demoted != null) {
          await demoted.stop();
          unawaited(demoted.dispose());
        }
        if (!await _start(ready, superseded)) {
          return Duration.zero;
        }
        final Duration duration = await ready.getDuration() ?? Duration.zero;
        AppLogger.debug(
          'Audio duration: ${duration.inMilliseconds}ms',
          tag: 'AudioPlayerService',
        );
        return duration;
      }

      final AudioPlayer player = await _getOrCreatePlayer();
      // A later call may already load its own sentence into this player.
      if (superseded()) {
        return Duration.zero;
      }
      _sourceGeneration = playbackGeneration;

      await player.setSource(DeviceFileSource(audioPath));
      if (!await _start(player, superseded)) {
        return Duration.zero;
      }

      // Return the audio duration for syncing animation
      final Duration duration = await player.getDuration() ?? Duration.zero;
      AppLogger.debug(
        'Audio duration: ${duration.inMilliseconds}ms',
        tag: 'AudioPlayerService',
      );
      return duration;
    } catch (e) {
      AppLogger.error(
        'Failed to play audio',
        tag: 'AudioPlayerService',
        error: e,
      );
      rethrow;
    }
  }

  /// Play an audio asset from the assets folder, fire-and-forget, on its own
  /// player: a sentence playing meanwhile plays on and still completes, and
  /// [stop] (a speech interruption) leaves the asset alone. It takes no
  /// audio focus: on Android that would pause the sentence. Silent while the
  /// app is away or the sound effects are off.
  Future<void> playAsset(String assetPath, {double volume = 1.0}) async {
    if (!_assetsAudible) {
      return;
    }
    final int call = ++_assetCall;
    try {
      AppLogger.debug('Playing asset: $assetPath', tag: 'AudioPlayerService');

      final AudioPlayer player = _assetPlayer ??= newAudioPlayer();
      await player.setAudioContext(mixWithOthersContext());
      await player.setSource(AssetSource(assetPath));
      await player.setVolume(volume);
      if (call != _assetCall) {
        return;
      }
      await player.resume();
    } catch (e) {
      AppLogger.error(
        'Failed to play asset',
        tag: 'AudioPlayerService',
        error: e,
      );
    }
  }

  bool get _assetsAudible => !_paused.value && (_effectsEnabled?.value ?? true);

  /// Cuts the asset under way, or still loading, once it may not be heard.
  void _hushAsset() {
    if (_assetsAudible) {
      return;
    }
    _assetCall++;
    unawaited(
      _assetPlayer?.stop().catchError((Object e) {
        AppLogger.error(
          'Failed to stop asset',
          tag: 'AudioPlayerService',
          error: e,
        );
      }),
    );
  }

  /// Stop current playback
  Future<void> stop() async {
    try {
      _playbackGeneration++;
      _speaking = false;
      _openGate();
      final AudioPlayer? player = _player;
      if (player != null) {
        await player.stop();
      }
      final AudioPlayer? nextPlayer = _nextPlayer;
      if (nextPlayer != null) {
        await nextPlayer.stop();
      }
      _preloadedPath = null;
    } catch (e) {
      AppLogger.error(
        'Failed to stop audio',
        tag: 'AudioPlayerService',
        error: e,
      );
    }
  }

  /// Dispose resources
  void dispose() {
    _playbackGeneration++;
    _speaking = false;
    _openGate();
    _assetCall++;
    _effectsEnabled?.removeListener(_hushAsset);
    final AudioPlayer? player = _player;
    _player = null;
    if (player != null) {
      unawaited(player.dispose());
    }
    final AudioPlayer? nextPlayer = _nextPlayer;
    _nextPlayer = null;
    if (nextPlayer != null) {
      unawaited(nextPlayer.dispose());
    }
    final AudioPlayer? assetPlayer = _assetPlayer;
    _assetPlayer = null;
    if (assetPlayer != null) {
      unawaited(assetPlayer.dispose());
    }
    unawaited(_completionSubscription?.cancel());
    _completionSubscription = null;
    _preloadedPath = null;
    _playbackCompleteController.close();
    _paused.dispose();
  }

  /// Current position of the active player, null when no player is active
  /// (or the position cannot be read). Consumed by the playback clock.
  Future<Duration?> currentPosition() async {
    final AudioPlayer? player = _player;
    if (player == null) {
      return null;
    }
    try {
      return await player.getCurrentPosition();
    } catch (e) {
      AppLogger.error(
        'Failed to read playback position',
        tag: 'AudioPlayerService',
        error: e,
      );
      return null;
    }
  }

  /// Stream that emits when playback completes
  Stream<void> get onPlaybackComplete => _playbackCompleteController.stream;
}
