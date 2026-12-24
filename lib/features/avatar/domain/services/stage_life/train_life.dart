import 'dart:math' as math;

import 'stage_life_frame.dart';

// ---- the landscape: how long one strip is before it repeats (px of the
// 832 px artboard, `TOURS` in `rive/ghibli/modules/60_train.py`) and how fast it
// goes by (px per second): the nearer, the faster.
const List<({String name, double length, double speed})> _strips =
    <({String name, double length, double speed})>[
      (name: 'trainCiel', length: 462, speed: 3),
      (name: 'trainNuages', length: 846, speed: 6),
      (name: 'trainCote', length: 1382, speed: 10),
      (name: 'trainViaduc', length: 1230, speed: 45),
      (name: 'trainRive', length: 2196, speed: 230),
      (name: 'trainPoteaux', length: 900, speed: 260),
    ];
// Reduced motion: the landscape barely drifts.
const double _calmSpeed = .08;

// ---- the tunnel: its travel past the window (px), its speed (px per second),
// and what of it is dark (from the wall's shade at one end to the other's).
const double _tunnelTravel = 4149, _tunnelSpeed = 420;
const double _darkFrom = 400, _darkTo = 3344, _pane = 397;
// The eyes get used to it: how fast the compartment follows the window.
const double _nightfall = 3, _daybreak = 2.2;
// Before the first tunnel of a trip, and between two (seconds).
const double _firstMin = 50, _firstMax = 110;
const double _nextMin = 150, _nextMax = 330;

// ---- the curtains: five drawings, 0 open and 4 closed, at this many per
// second; the light follows.
const int _closed = 4;
const double _drawingsPerSecond = 10, _lightSpeed = 8;
// How much of the sun a passing shade takes.
const double _passingShade = .16;

/// The light on the avatar: lit side, shaded side, rim, and the rim's
/// strength.
typedef _Light = ({int lit, int shade, int rim, double rimStrength});

const _Light _day = (
  lit: 0xFFFFF6EE,
  shade: 0xFFF4E8E2,
  rim: 0xFFFFFFFF,
  rimStrength: .45,
);
// Warm and soft, through the cloth.
const _Light _curtained = (
  lit: 0xFFE8CCB2,
  shade: 0xFFC8ACA2,
  rim: 0xFFFFE2B8,
  rimStrength: .2,
);
// Only the ceiling lamp, dim.
const _Light _tunnel = (
  lit: 0xFFB29A86,
  shade: 0xFF9690A6,
  rim: 0xFFFFD9A0,
  rimStrength: .12,
);

/// The train by day: the landscape going by, the curtains, the tunnel, and the
/// light the window throws on the avatar.
///
/// The light is given by [lit], [shade], [rim] and [rimStrength], not written
/// in the frame: the place on screen decides which light the avatar gets.
class TrainLife implements StageLifePart {
  TrainLife([int? seed]) : _random = math.Random(seed) {
    board();
    for (int i = 0; i < _strips.length; i++) {
      _phases[i] = _random.nextDouble();
    }
  }

  final math.Random _random;

  /// Reduced motion: the landscape barely drifts, nothing shakes, no tunnel.
  bool calm = false;

  /// Whether the curtains are open (or on their way there).
  bool curtainOpen = true;

  int lit = _day.lit;
  int shade = _day.shade;
  int rim = _day.rim;
  double rimStrength = _day.rimStrength;

  final List<double> _phases = List<double>.filled(_strips.length, 0);

  /// Between two drawings of the curtains, 0..[_closed].
  double _curtain = 0;
  double _open = 1;

  double _tunnelIn = 0;

  /// How far the tunnel has gone by (px); null outside.
  double? _tunnelAt;
  double _dark = 0;

  /// Whether the window is in the dark of the tunnel.
  bool get inTunnel => _covered > .5;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  /// The avatar gets on: daylight, and a while before the first tunnel. The
  /// curtains stay as they were left.
  void board() {
    _tunnelAt = null;
    _dark = 0;
    _tunnelIn = _between(_firstMin, _firstMax);
  }

  /// The tunnel starts now (nothing if the train is already in it).
  void startTunnel() => _tunnelAt ??= 0;

  /// The dark share of the window, 0..1.
  double get _covered {
    final double? at = _tunnelAt;
    if (at == null) return 0;
    return math
        .min((at - _darkFrom) / _pane, (_darkTo + _pane - at) / _pane)
        .clamp(0, 1)
        .toDouble();
  }

  @override
  void advance(StageLifeFrame frame) {
    _pass(frame);
    _enterTunnel(frame);
    _curtains(frame);
    _light(frame);
  }

  void _pass(StageLifeFrame frame) {
    final double step = frame.dt * (calm ? _calmSpeed : 1);
    for (int i = 0; i < _strips.length; i++) {
      final ({double length, String name, double speed}) strip = _strips[i];
      _phases[i] = (_phases[i] + step * strip.speed / strip.length) % 1;
      frame.numbers[strip.name] = _phases[i];
    }
  }

  void _enterTunnel(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (calm) {
      _tunnelAt = null;
    } else if (_tunnelAt == null) {
      _tunnelIn -= dt;
      if (_tunnelIn <= 0) startTunnel();
    }
    final double? at = _tunnelAt;
    if (at != null) {
      final double next = at + _tunnelSpeed * dt;
      _tunnelAt = next < _tunnelTravel ? next : null;
      if (_tunnelAt == null) _tunnelIn = _between(_nextMin, _nextMax);
    }
    final double covered = _covered;
    _dark = glide(_dark, covered, covered > _dark ? _nightfall : _daybreak, dt);
    if (_dark < .001) _dark = 0;
    final Map<String, double> n = frame.numbers;
    n['trainTunnel'] = (_tunnelAt ?? 0) / _tunnelTravel;
    n['trainNoir'] = _dark;
    n['trainSecousse'] = calm ? 0 : .6 + .4 * _dark;
  }

  void _curtains(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.curtain)) {
      curtainOpen = !curtainOpen;
      frame.sounds.add(StageSound.curtain);
    }
    final double aim = curtainOpen ? 0 : _closed.toDouble();
    final double step = frame.dt * _drawingsPerSecond;
    _curtain = aim > _curtain
        ? math.min(aim, _curtain + step)
        : math.max(aim, _curtain - step);
    // Always a whole drawing.
    frame.numbers['trainRideau'] = _curtain.roundToDouble();
    _open = glide(_open, 1 - _curtain / _closed, _lightSpeed, frame.dt);
  }

  void _light(StageLifeFrame frame) {
    final double t = frame.t;
    final double cloud = calm
        ? 0
        : _passingShade *
              (.5 + .3 * math.sin(t * .43) + .2 * math.sin(t * 1.13 + 2));
    final double sun = _open * (1 - cloud);
    frame.numbers['trainJour'] = sun * (1 - _dark);
    lit = mixColor(mixColor(_curtained.lit, _day.lit, sun), _tunnel.lit, _dark);
    shade = mixColor(
      mixColor(_curtained.shade, _day.shade, sun),
      _tunnel.shade,
      _dark,
    );
    rim = mixColor(mixColor(_curtained.rim, _day.rim, sun), _tunnel.rim, _dark);
    final double strength =
        _curtained.rimStrength +
        (_day.rimStrength - _curtained.rimStrength) * sun;
    rimStrength = strength + (_tunnel.rimStrength - strength) * _dark;
  }
}
