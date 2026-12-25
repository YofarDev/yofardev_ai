import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../utils/logger.dart';
import 'mix_with_others_context.dart';
import 'new_audio_player.dart';

/// Plays one short sound at a time (a low-latency pool slot).
abstract interface class FoleyPlayer {
  /// Plays the bundled [asset] (relative to `assets/`) at [volume] (0..1).
  Future<void> play(String asset, double volume);

  Future<void> dispose();
}

/// The two haptics the stage uses (behind an interface so tests use fakes).
abstract interface class HapticsSink {
  void selectionClick();

  void lightImpact();
}

/// [FoleyPlayer] over an `audioplayers` [AudioPlayer] in
/// [PlayerMode.lowLatency] (Android's SoundPool: short sounds, no seek).
class AudioPlayersFoleyPlayer implements FoleyPlayer {
  AudioPlayer? _player;

  @override
  Future<void> play(String asset, double volume) async {
    AudioPlayer? player = _player;
    if (player == null) {
      player = _player = newAudioPlayer();
      await player.setAudioContext(mixWithOthersContext());
      await player.setReleaseMode(ReleaseMode.stop);
    }
    await player.stop();
    await player.play(
      AssetSource(asset),
      volume: volume,
      mode: PlayerMode.lowLatency,
    );
  }

  @override
  Future<void> dispose() async {
    await _player?.dispose();
    _player = null;
  }
}

/// The two haptics of a scene drag.
enum DragHaptic {
  /// A drag's start and its steps.
  selection,

  /// A pull past its threshold, a flare.
  impact,
}

/// [HapticsSink] over Flutter's [HapticFeedback]: the only haptic path in
/// `lib/` (`test/haptics_path_test.dart` bans any other).
///
/// The system's haptics switch wins: on Android [HapticFeedback] runs
/// `View.performHapticFeedback` without `FLAG_IGNORE_GLOBAL_SETTING`, so
/// "touch feedback" off silences it; on iOS it drives a
/// `UIFeedbackGenerator`, which the system's "System Haptics" switch gates.
/// The app's own sound-effects setting gates it as well ([FoleyService]
/// is silent, haptics included, while it is off). No direct vibration
/// (a `Vibration` plugin, `HapticFeedback.vibrate`, a platform channel)
/// ever bypasses either switch.
class SystemHaptics implements HapticsSink {
  const SystemHaptics();

  @override
  void selectionClick() => unawaited(HapticFeedback.selectionClick());

  @override
  void lightImpact() => unawaited(HapticFeedback.lightImpact());
}

/// Foley and haptics from the avatar's Rive events.
///
/// [play] takes a `foley` event's `kind` (a key of [variants]) and plays the
/// next of its generated variants ([variants], round robin;
/// `assets/foley/<kind>_<n>.wav`) on the next of [poolSize] players, at
/// [volume] (unless [volumes] gives the kind its own level); a kind repeating
/// within its gap ([minGap], or [gaps]) is dropped (a looping clip can never spam it); `click` also fires a light
/// impact. [propTap] fires a selection click (scene props, the avatar's head
/// and body). [haptic] is a scene drag's haptic, at least
/// [dragHapticGap] apart. `bell` is the mountain hut's bell, rung by its
/// rope.
///
/// Silent, and without haptics, while [enabled] (the sound-effects setting)
/// is off or the app is paused ([setPaused]).
class FoleyService {
  FoleyService({
    required FoleyPlayer Function() createPlayer,
    required HapticsSink haptics,
    required ValueListenable<bool> enabled,
    DateTime Function()? now,
    this.poolSize = 3,
  }) : _createPlayer = createPlayer,
       _haptics = haptics,
       _enabled = enabled,
       _now = now ?? DateTime.now;

  /// Generated variants per kind (see `rive/tools/gen_foley.py` and
  /// `rive/ghibli/sounds/`).
  static const Map<String, int> variants = <String, int>{
    'step': 4,
    'cloth': 2,
    'click': 1,
    'paper': 2,
    'bell': 1,
    'owl': 1,
    'embers': 2,
    'lamp': 1,
    'purr': 1,
    'curtain': 1,
    'servo': 2,
    'thunder': 2,
    'chime': 1,
    'steam': 1,
    'wipe': 2,
    'gull': 2,
    'flap': 1,
    'leaves': 2,
    'scurry': 1,
    'switch': 1,
    'radio': 1,
    'propeller': 1,
    'drip': 2,
  };

  static const double volume = 0.5;
  static const double stepVolume = 0.35;
  static const Map<String, double> volumes = <String, double>{
    'step': stepVolume,
    'owl': 0.45,
    'embers': 0.8,
    'lamp': 0.6,
    'purr': 0.6,
    'curtain': 0.6,
    'servo': 0.3,
    'chime': 0.4,
    'steam': 0.45,
    'wipe': 0.35,
    'gull': 0.3,
    'leaves': 0.45,
    'scurry': 0.55,
    'switch': 0.6,
    'radio': 0.25,
    'propeller': 0.6,
    'drip': 0.4,
  };
  static const Duration minGap = Duration(milliseconds: 90);

  /// Longer than [minGap]: a sound that lasts never stacks on itself.
  static const Map<String, Duration> gaps = <String, Duration>{
    'owl': Duration(milliseconds: 400),
    'embers': Duration(milliseconds: 400),
    'purr': Duration(milliseconds: 3000),
    'curtain': Duration(milliseconds: 300),
    'servo': Duration(milliseconds: 1200),
    'thunder': Duration(milliseconds: 4000),
    'chime': Duration(milliseconds: 3000),
    'steam': Duration(milliseconds: 2000),
    'wipe': Duration(milliseconds: 450),
    'gull': Duration(milliseconds: 1500),
    'flap': Duration(milliseconds: 1500),
    'leaves': Duration(milliseconds: 700),
    'scurry': Duration(milliseconds: 900),
    'radio': Duration(milliseconds: 1200),
    'propeller': Duration(milliseconds: 2500),
  };

  /// Drag haptics closer than this to the previous one are dropped.
  static const Duration dragHapticGap = Duration(milliseconds: 60);
  static const String assetDir = 'foley';

  final FoleyPlayer Function() _createPlayer;
  final HapticsSink _haptics;
  final ValueListenable<bool> _enabled;
  final DateTime Function() _now;
  final int poolSize;

  final List<FoleyPlayer> _pool = <FoleyPlayer>[];
  int _nextPlayer = 0;
  final Map<String, int> _nextVariant = <String, int>{};
  final Map<String, DateTime> _lastPlayed = <String, DateTime>{};
  DateTime? _lastDragHaptic;
  DragHaptic? _lastDragHapticKind;
  bool _paused = false;

  bool get _audible => _enabled.value && !_paused;

  /// The app went to the background (true) or came back (false).
  void setPaused(bool paused) => _paused = paused;

  /// A `foley` event of [kind]; [haptic] false keeps `click` silent to the
  /// hand (a drag sends its own haptic).
  void play(String kind, {bool haptic = true}) {
    final int? count = variants[kind];
    if (count == null) {
      AppLogger.debug('FoleyService: unknown kind $kind', tag: 'FoleyService');
      return;
    }
    if (!_audible) {
      return;
    }
    final DateTime now = _now();
    final DateTime? last = _lastPlayed[kind];
    if (last != null && now.difference(last) < (gaps[kind] ?? minGap)) {
      return;
    }
    _lastPlayed[kind] = now;
    final int variant = (_nextVariant[kind] ?? 0) % count;
    _nextVariant[kind] = variant + 1;
    final FoleyPlayer player = _player();
    unawaited(
      player
          .play('$assetDir/${kind}_$variant.wav', volumes[kind] ?? volume)
          .catchError((Object e) {
            AppLogger.warning(
              'FoleyService: $kind failed ($e)',
              tag: 'FoleyService',
            );
          }),
    );
    if (kind == 'click' && haptic) {
      _haptics.lightImpact();
    }
  }

  /// A scene drag's haptic; dropped within [dragHapticGap] of the last one,
  /// except an impact after a selection click (a pull's threshold or a flare
  /// is never swallowed by the drag's start or steps).
  void haptic(DragHaptic haptic) {
    if (!_audible) {
      return;
    }
    final DateTime now = _now();
    final DateTime? last = _lastDragHaptic;
    final bool outranks =
        haptic == DragHaptic.impact &&
        _lastDragHapticKind == DragHaptic.selection;
    if (last != null && now.difference(last) < dragHapticGap && !outranks) {
      return;
    }
    _lastDragHaptic = now;
    _lastDragHapticKind = haptic;
    switch (haptic) {
      case DragHaptic.selection:
        _haptics.selectionClick();
      case DragHaptic.impact:
        _haptics.lightImpact();
    }
  }

  /// A tap on a scene prop or the avatar.
  void propTap() {
    if (_audible) {
      _haptics.selectionClick();
    }
  }

  FoleyPlayer _player() {
    if (_pool.length < poolSize) {
      final FoleyPlayer player = _createPlayer();
      _pool.add(player);
      return player;
    }
    final FoleyPlayer player = _pool[_nextPlayer % _pool.length];
    _nextPlayer++;
    return player;
  }

  Future<void> dispose() async {
    for (final FoleyPlayer player in _pool) {
      await player.dispose();
    }
    _pool.clear();
  }
}
