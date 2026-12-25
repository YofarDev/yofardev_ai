import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../models/avatar_scene.dart';
import '../../utils/logger.dart';
import 'mix_with_others_context.dart';
import 'new_audio_player.dart';

/// One looping bed (behind an interface so tests use fakes).
abstract interface class BedPlayer {
  /// Starts looping the bundled [asset] (relative to `assets/`) at [volume].
  Future<void> start(String asset, double volume);

  Future<void> setVolume(double volume);

  Future<void> stop();

  Future<void> dispose();
}

/// [BedPlayer] over an `audioplayers` [AudioPlayer] in loop mode.
///
/// The last call wins, whatever the platform is still doing: [start] takes
/// several round trips (set the player up, load the loop, play it), and a
/// [stop] in the middle of them must not be followed by the sound. So both
/// only say what is wanted, and one loop ([_follow]) brings the player there,
/// looking again after every answer.
class AudioPlayersBedPlayer implements BedPlayer {
  AudioPlayer? _player;
  bool _ready = false;

  /// The loop that should be heard, and the one that is; null: none.
  String? _wanted;
  String? _looping;
  double _volume = 0;
  bool _following = false;

  @override
  Future<void> start(String asset, double volume) {
    _wanted = asset;
    _volume = volume;
    return _follow();
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume;
    if (_looping != null) {
      await _player?.setVolume(volume);
    }
  }

  @override
  Future<void> stop() {
    _wanted = null;
    return _follow();
  }

  @override
  Future<void> dispose() async {
    _wanted = _looping = null;
    final AudioPlayer? player = _player;
    _player = null;
    _ready = false;
    await player?.dispose();
  }

  /// Brings the player to what is wanted; a call while it is on its way only
  /// changes the goal.
  Future<void> _follow() async {
    if (_following) {
      return;
    }
    _following = true;
    try {
      while (_wanted != _looping) {
        final String? wanted = _wanted;
        final AudioPlayer player = _player ??= newAudioPlayer();
        if (_looping != null) {
          _looping = null;
          await player.stop();
          continue;
        }
        if (!_ready) {
          await player.setAudioContext(mixWithOthersContext());
          await player.setReleaseMode(ReleaseMode.loop);
          _ready = identical(player, _player);
          continue;
        }
        await player.setSource(AssetSource(wanted!));
        if (_wanted != wanted) {
          continue;
        }
        // From here [setVolume] writes to the player itself.
        _looping = wanted;
        await player.setVolume(_volume);
        if (_wanted == wanted) {
          await player.resume();
        }
      }
    } finally {
      _following = false;
    }
  }
}

/// Whether [asset] (relative to `assets/`) is in the app bundle's asset
/// manifest; false when the manifest cannot be read.
Future<bool> bundledAssetExists(String asset) async {
  try {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
      rootBundle,
    );
    return manifest.listAssets().contains('assets/$asset');
  } on Object catch (_) {
    return false;
  }
}

/// The ambient beds, driven by the scene state:
///
/// - **crackle** (campfire, and mountainHut's stove at [hutCrackleScale] of
///   the campfire's level): [crackleVolume] × (0.6 + 0.4 × the campfire's
///   flicker); a `flare` ([onFlare]) swells it to [flareVolume] for
///   [flareLength];
/// - **crickets**: [cricketsVolume], at the campfire only;
/// - **city**: [cityVolume], far away behind the living room's open window;
/// - **train**: [trainVolume], the train compartment rolling, and **tunnel**:
///   [tunnelVolume], the same train closed in; [setTunnel] cross-fades one
///   into the other;
/// - **the place's own** ([placeBeds]): the rain on the library's and the
///   cafe's window (with its clock, with its voices), the waves of the beach,
///   the birds of the forest, the ship's hum. It is part of what the scene
///   shows, so it follows no weather;
/// - **wind**: the scene's base ([windBaseOf]: rooftop 0.036, beach 0.024,
///   forestCabin 0.020, every other scene 0) × (0.5 + 0.5 × the world's wind), × 0.5 while the wind is
///   unknown (no own-location report); a `gust` ([onGust]) swells it to
///   [gustSwell] × the base for [gustLength]. When [assetAvailable] is given
///   the bed waits for it and never starts if [windAsset] is missing (logged
///   once).
///
/// Every volume eases linearly over [ease] (a scene change, at a journey's
/// cut, cross-fades them); all duck to [duck] while the avatar speaks. A
/// bed starts when its volume rises above 0 and stops once it eased back to
/// 0. Pausing the app or turning the sound-effects setting off ([enabled])
/// stops all at once; reduce motion does not mute them. Every player mixes
/// with other audio and never takes focus (`mixWithOthersContext`).
class AmbientBedService {
  AmbientBedService({
    required BedPlayer Function() createPlayer,
    required ValueListenable<bool> enabled,
    required double Function(AvatarScene scene) flickerOf,
    DateTime Function()? now,
    Stream<bool>? speaking,
    Stream<void>? flares,
    ValueListenable<double?>? wind,
    Stream<void>? gusts,
    Future<bool> Function(String asset)? assetAvailable,
    VoidCallback? onSceneLeft,
    AvatarScene scene = AvatarScene.defaultScene,
  }) : _createPlayer = createPlayer,
       _onSceneLeft = onSceneLeft,
       _enabled = enabled,
       _flickerOf = flickerOf,
       _now = now ?? DateTime.now,
       _windSource = wind,
       _scene = scene {
    _crackle = _Bed('foley/bed_fire.wav');
    _crickets = _Bed('foley/bed_crickets.wav');
    _city = _Bed('foley/bed_city.wav');
    _train = _Bed('foley/bed_train.wav');
    _tunnel = _Bed('foley/bed_tunnel.wav');
    _wind = _Bed(windAsset);
    enabled.addListener(_update);
    wind?.addListener(_update);
    if (speaking != null) {
      _subscriptions.add(speaking.listen(setSpeaking));
    }
    if (flares != null) {
      _subscriptions.add(flares.listen((_) => onFlare()));
    }
    if (gusts != null) {
      _subscriptions.add(gusts.listen((_) => onGust()));
    }
    if (assetAvailable != null) {
      _wind.available = false;
      unawaited(_checkWindAsset(assetAvailable));
    }
    _update();
  }

  /// The wind bed's loop (relative to `assets/`), generated by
  /// `rive/tools/gen_foley.py`.
  static const String windAsset = 'foley/bed_wind.wav';

  // The beds' absolute levels, set by ear: low enough that the ambience never
  // competes with the voice.
  static const double crackleVolume = 0.080;
  static const double flareVolume = 0.15;
  static const double cricketsVolume = 0.12;
  static const double cityVolume = 0.036;
  static const double trainVolume = 0.045;
  static const double tunnelVolume = 0.050;
  static const Duration flareLength = Duration(seconds: 2);

  /// The bed of each place that has one of its own: its loop and its level.
  static const Map<AvatarScene, (String, double)> placeBeds =
      <AvatarScene, (String, double)>{
        AvatarScene.library: ('foley/bed_library.wav', 0.040),
        AvatarScene.cafe: ('foley/bed_cafe.wav', 0.042),
        AvatarScene.beach: ('foley/bed_waves.wav', 0.052),
        AvatarScene.forestCabin: ('foley/bed_forest.wav', 0.052),
        AvatarScene.deepSpace: ('foley/bed_ship.wav', 0.028),
        AvatarScene.workshop: ('foley/bed_waves.wav', 0.026),
        AvatarScene.greenhouse: ('foley/bed_greenhouse.wav', 0.050),
      };

  /// A `gust` swells the wind to this many times the scene's base for
  /// [gustLength].
  static const double gustSwell = 1.5;
  static const Duration gustLength = Duration(seconds: 2);

  /// The stove in mountainHut crackles at this fraction of the campfire's
  /// level.
  static const double hutCrackleScale = 0.6;
  static const double duck = 0.5;
  static const Duration ease = Duration(milliseconds: 800);

  /// How often a volume ramp is stepped.
  static const Duration step = Duration(milliseconds: 50);

  final BedPlayer Function() _createPlayer;
  final ValueListenable<bool> _enabled;
  final double Function(AvatarScene scene) _flickerOf;
  final DateTime Function() _now;
  final ValueListenable<double?>? _windSource;

  /// Told when the scene changes: the sounds the old one had started fade
  /// with its beds.
  final VoidCallback? _onSceneLeft;
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  late final _Bed _crackle;
  late final _Bed _crickets;
  late final _Bed _city;
  late final _Bed _train;
  late final _Bed _tunnel;
  final Map<AvatarScene, _Bed> _places = <AvatarScene, _Bed>{
    for (final MapEntry<AvatarScene, (String, double)> place
        in placeBeds.entries)
      place.key: _Bed(place.value.$1),
  };
  late final _Bed _wind;
  AvatarScene _scene;
  bool _speaking = false;
  bool _inTunnel = false;
  bool _paused = false;
  DateTime? _flareUntil;
  DateTime? _gustUntil;
  Timer? _timer;
  bool _disposed = false;

  /// The crackle bed's current volume (for tests and the capture log).
  double get crackleVolumeNow => _crackle.volumeAt(_now());

  /// The crickets bed's current volume.
  double get cricketsVolumeNow => _crickets.volumeAt(_now());

  /// The city bed's current volume.
  double get cityVolumeNow => _city.volumeAt(_now());

  /// The train bed's current volume, outside and inside the tunnel.
  double get trainVolumeNow => _train.volumeAt(_now());
  double get tunnelVolumeNow => _tunnel.volumeAt(_now());

  /// The current volume of [scene]'s own bed; 0 when it has none.
  double placeVolumeNow(AvatarScene scene) =>
      _places[scene]?.volumeAt(_now()) ?? 0;

  /// The wind bed's current volume.
  double get windVolumeNow => _wind.volumeAt(_now());

  /// Whether each bed's player is running.
  bool get cracklePlaying => _crackle.playing;
  bool get cricketsPlaying => _crickets.playing;
  bool get cityPlaying => _city.playing;
  bool get trainPlaying => _train.playing;
  bool get tunnelPlaying => _tunnel.playing;
  bool placePlaying(AvatarScene scene) => _places[scene]?.playing ?? false;
  bool get windPlaying => _wind.playing;

  List<_Bed> get _beds => <_Bed>[
    _crackle,
    _crickets,
    _city,
    _train,
    _tunnel,
    ..._places.values,
    _wind,
  ];

  /// The scene on screen (a journey changes it at its cut).
  void setScene(AvatarScene scene) {
    if (scene == _scene) {
      return;
    }
    _scene = scene;
    _flareUntil = null;
    _gustUntil = null;
    _onSceneLeft?.call();
    _update();
  }

  /// The train goes into its tunnel (true) or is out of it: its sound closes
  /// in.
  void setTunnel(bool inTunnel) {
    if (inTunnel == _inTunnel) {
      return;
    }
    _inTunnel = inTunnel;
    _update();
  }

  /// The avatar speaks: the beds duck.
  void setSpeaking(bool speaking) {
    if (speaking == _speaking) {
      return;
    }
    _speaking = speaking;
    _update();
  }

  /// A `flare` scene event (campfire, mountainHut): the crackle swells for a
  /// moment.
  void onFlare() {
    if (_crackleScale(_scene) == 0) {
      return;
    }
    _flareUntil = _now().add(flareLength);
    _update();
  }

  /// A `gust` scene event (forestCabin): the wind swells for a moment, in a
  /// scene that hears the wind.
  void onGust() {
    if (windBaseOf(_scene) == 0) {
      return;
    }
    _gustUntil = _now().add(gustLength);
    _update();
  }

  /// The app went to the background (true): the beds stop at once.
  void setPaused(bool paused) {
    if (paused == _paused) {
      return;
    }
    _paused = paused;
    _update();
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    _enabled.removeListener(_update);
    _windSource?.removeListener(_update);
    for (final StreamSubscription<dynamic> s in _subscriptions) {
      await s.cancel();
    }
    for (final _Bed bed in _beds) {
      await bed.player?.dispose();
    }
  }

  // — internals —

  bool get _silent => !_enabled.value || _paused;

  Future<void> _checkWindAsset(
    Future<bool> Function(String asset) assetAvailable,
  ) async {
    bool found;
    try {
      found = await assetAvailable(windAsset);
    } on Object catch (_) {
      found = false;
    }
    if (_disposed) {
      return;
    }
    if (!found) {
      AppLogger.warning(
        'AmbientBedService: $windAsset is not bundled; no wind bed',
        tag: 'AmbientBedService',
      );
      return;
    }
    _wind.available = true;
    _update();
  }

  /// The wind bed's level in [scene] at full wind. The campfire has its own
  /// bed (fire and crickets), the hut only its fire.
  static double windBaseOf(AvatarScene scene) => switch (scene) {
    AvatarScene.forestCabin => 0.020,
    AvatarScene.rooftop => 0.036,
    AvatarScene.beach => 0.024,
    AvatarScene.campfire ||
    AvatarScene.mountainHut ||
    AvatarScene.livingRoom ||
    AvatarScene.deepSpace ||
    AvatarScene.cafe ||
    AvatarScene.trainCompartment ||
    AvatarScene.library ||
    AvatarScene.workshop ||
    AvatarScene.greenhouse => 0,
  };

  static double _crackleScale(AvatarScene scene) => switch (scene) {
    AvatarScene.campfire => 1,
    AvatarScene.mountainHut => hutCrackleScale,
    AvatarScene.livingRoom ||
    AvatarScene.beach ||
    AvatarScene.deepSpace ||
    AvatarScene.cafe ||
    AvatarScene.rooftop ||
    AvatarScene.forestCabin ||
    AvatarScene.trainCompartment ||
    AvatarScene.library ||
    AvatarScene.workshop ||
    AvatarScene.greenhouse => 0,
  };

  double _crackleTarget(DateTime now) {
    final double scale = _crackleScale(_scene);
    if (scale == 0) {
      return 0;
    }
    final DateTime? until = _flareUntil;
    final double base = until != null && now.isBefore(until)
        ? flareVolume
        // the campfire's level, whichever fire is burning (the hut's stove
        // is that, scaled)
        : crackleVolume *
              (0.6 + 0.4 * _flickerOf(AvatarScene.campfire).clamp(0.0, 1.0));
    return base * scale * (_speaking ? duck : 1);
  }

  double _cricketsTarget() => _scene == AvatarScene.campfire
      ? cricketsVolume * (_speaking ? duck : 1)
      : 0;

  double _cityTarget() => _scene == AvatarScene.livingRoom
      ? cityVolume * (_speaking ? duck : 1)
      : 0;

  double _trainTarget({required bool tunnel}) =>
      _scene == AvatarScene.trainCompartment && tunnel == _inTunnel
      ? (tunnel ? tunnelVolume : trainVolume) * (_speaking ? duck : 1)
      : 0;

  double _placeTarget(AvatarScene scene) =>
      scene == _scene ? placeBeds[scene]!.$2 * (_speaking ? duck : 1) : 0;

  double _windTarget(DateTime now) {
    final double base = windBaseOf(_scene);
    if (base == 0 || !_wind.available) {
      return 0;
    }
    final DateTime? until = _gustUntil;
    final double? wind = _windSource?.value;
    final double level = until != null && now.isBefore(until)
        ? gustSwell
        : (wind == null || wind.isNaN ? 0.5 : 0.5 + 0.5 * wind.clamp(0.0, 1.0));
    return base * level * (_speaking ? duck : 1);
  }

  void _update() {
    if (_disposed) {
      return;
    }
    final DateTime now = _now();
    if (_silent) {
      _timer?.cancel();
      _timer = null;
      for (final _Bed bed in _beds) {
        bed.silence();
      }
      return;
    }
    _crackle.aim(_crackleTarget(now), now);
    _crickets.aim(_cricketsTarget(), now);
    _city.aim(_cityTarget(), now);
    _train.aim(_trainTarget(tunnel: false), now);
    _tunnel.aim(_trainTarget(tunnel: true), now);
    for (final MapEntry<AvatarScene, _Bed> place in _places.entries) {
      place.value.aim(_placeTarget(place.key), now);
    }
    _wind.aim(_windTarget(now), now);
    _apply(now);
  }

  /// Writes the current volumes, starts and stops the players, and steps
  /// again while a ramp runs (or when a flare or a gust ends).
  void _apply(DateTime now) {
    for (final _Bed bed in _beds) {
      bed.apply(now, _createPlayer);
    }
    _timer?.cancel();
    _timer = null;
    if (_beds.any((_Bed bed) => bed.ramping(now))) {
      _timer = Timer(step, () => _apply(_now()));
      return;
    }
    final DateTime? until = _nextSwellEnd();
    if (until == null) {
      return;
    }
    if (!until.isAfter(now)) {
      // a swell ended while a ramp ran: ease back now
      _endSwells(now);
      _update();
      return;
    }
    _timer = Timer(until.difference(now), () {
      // the swell due now ends even if the clock reads a hair early
      _endSwells(until);
      _update();
    });
  }

  /// The earliest end of a running flare or gust.
  DateTime? _nextSwellEnd() {
    final DateTime? flare = _flareUntil;
    final DateTime? gust = _gustUntil;
    if (flare == null || gust == null) {
      return flare ?? gust;
    }
    return flare.isBefore(gust) ? flare : gust;
  }

  /// Drops the swells that are over at [now].
  void _endSwells(DateTime now) {
    final DateTime? flare = _flareUntil;
    if (flare != null && !flare.isAfter(now)) {
      _flareUntil = null;
    }
    final DateTime? gust = _gustUntil;
    if (gust != null && !gust.isAfter(now)) {
      _gustUntil = null;
    }
  }
}

/// One bed's player and its linear volume ramp.
class _Bed {
  _Bed(this.asset);

  final String asset;
  BedPlayer? player;
  bool playing = false;

  /// False while the asset is unchecked or missing: the bed stays silent.
  bool available = true;
  double _from = 0;
  double _to = 0;
  DateTime? _start;
  double? _written;

  double volumeAt(DateTime now) {
    final DateTime? start = _start;
    if (start == null) {
      return _to;
    }
    final double t =
        now.difference(start).inMicroseconds /
        AmbientBedService.ease.inMicroseconds;
    if (t >= 1) {
      return _to;
    }
    return _from + (_to - _from) * t.clamp(0.0, 1.0);
  }

  bool ramping(DateTime now) {
    final DateTime? start = _start;
    return start != null && now.difference(start) < AmbientBedService.ease;
  }

  /// Eases toward [target] from where the volume is now.
  void aim(double target, DateTime now) {
    if ((target - _to).abs() < 1e-9) {
      return;
    }
    _from = volumeAt(now);
    _to = target;
    _start = now;
  }

  void apply(DateTime now, BedPlayer Function() create) {
    final double volume = volumeAt(now);
    if (!ramping(now)) {
      _start = null;
    }
    if (volume > 0 && !playing) {
      playing = true;
      _written = volume;
      _run((player ??= create()).start(asset, volume));
      return;
    }
    if (volume <= 0 && playing && !ramping(now)) {
      playing = false;
      _written = null;
      _run(player?.stop());
      return;
    }
    if (playing && (_written == null || (volume - _written!).abs() > 1e-4)) {
      _written = volume;
      _run(player?.setVolume(volume));
    }
  }

  /// Stops at once (pause, setting off); the next start eases in from 0.
  void silence() {
    _from = 0;
    _to = 0;
    _start = null;
    if (playing) {
      playing = false;
      _written = null;
      _run(player?.stop());
    }
  }

  static void _run(Future<void>? future) {
    if (future == null) {
      return;
    }
    unawaited(
      future.catchError((Object e) {
        AppLogger.warning(
          'AmbientBedService: player failed ($e)',
          tag: 'AmbientBedService',
        );
      }),
    );
  }
}
