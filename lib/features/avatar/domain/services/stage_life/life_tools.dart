import 'dart:math' as math;

import 'stage_life_frame.dart';

/// Moves [from] towards [to] by at most [step].
double towards(double from, double to, double step) =>
    to > from ? math.min(to, from + step) : math.max(to, from - step);

/// [value] eased at both ends, 0..1.
double soften(double value) {
  final double k = value.clamp(0, 1).toDouble();
  return k * k * (3 - 2 * k);
}

/// A bump from 0 to 1 and back while [age] goes from 0 to [length], else 0.
double bump(double age, double length) =>
    age <= 0 || age >= length ? 0 : math.sin(math.pi * age / length);

/// Something that comes back after a wait drawn between two bounds (seconds).
class Now {
  Now(this._random, this.min, this.max, {double? first})
    : _left = first ?? min + (max - min) * _random.nextDouble();

  final math.Random _random;
  final double min;
  final double max;
  double _left;

  /// True on the frame it comes.
  bool comes(double dt) {
    _left -= dt;
    if (_left > 0) return false;
    _left = min + (max - min) * _random.nextDouble();
    return true;
  }

  /// It comes at the next frame.
  void hurry() => _left = 0;
}

/// Something that crosses the picture once each time it is started.
class Passing {
  Passing(this.seconds);

  /// How long it takes.
  final double seconds;
  double _age = -1;

  bool get going => _age >= 0;

  /// Sets it off, unless it is already on its way.
  void start() {
    if (!going) _age = 0;
  }

  /// How far it is, 0..1 (0: not there).
  double advance(double dt) {
    if (!going) return 0;
    _age += dt;
    if (_age >= seconds) _age = -1;
    return going ? _age / seconds : 0;
  }
}

/// A swing set off by a touch, that dies out: written -1..1.
class Shake {
  Shake({required this.perSecond, required this.fade});

  /// Swings per second, and how fast they die out.
  final double perSecond;
  final double fade;
  double _strength = 0, _age = 0;

  void start([double strength = 1]) {
    _strength = strength;
    _age = 0;
  }

  double advance(double dt) {
    if (_strength == 0) return 0;
    _age += dt;
    final double left = _strength * math.exp(-_age * fade);
    if (left < .004) _strength = 0;
    return left * math.sin(2 * math.pi * perSecond * _age);
  }
}

/// The unsteady light of a flame or an old bulb: around 0, at most 1 each way.
double flicker(double t) =>
    .5 * math.sin(t * 7.3) +
    .3 * math.sin(t * 12.7 + 1) +
    .2 * math.sin(t * 3.1);

/// Smooth noise in -1..1, a different one for each [seed].
double wander(double t, int seed) {
  final int i = t.floor();
  final double u = t - i, k = u * u * (3 - 2 * u);
  double hash(int n) {
    final double v = math.sin((n * 127.1 + seed * 311.7) % 6283.0) * 43758.5453;
    return 2 * (v - v.floorToDouble()) - 1;
  }

  return hash(i) + (hash(i + 1) - hash(i)) * k;
}

/// Shows the next drawing of the rising steam (the stage's `vapeur_prep.py`
/// draws a loop of [_steamDrawings]).
void drawSteam(StageLifeFrame frame, {bool calm = false}) =>
    frame.numbers['vapeurImage'] =
        (frame.t * (calm ? .5 : 1) * _steamPerSecond).floorToDouble() %
        _steamDrawings;

const int _steamDrawings = 24, _steamPerSecond = 10;

/// A point of the picture.
typedef Spot = (double x, double y);

/// The point at [k] (0..1) of the Bézier curve [a] [b] [c] [d].
Spot along(Spot a, Spot b, Spot c, Spot d, double k) {
  final double q = 1 - k;
  double mix(double a, double b, double c, double d) =>
      q * q * q * a + 3 * q * q * k * b + 3 * q * k * k * c + k * k * k * d;
  return (mix(a.$1, b.$1, c.$1, d.$1), mix(a.$2, b.$2, c.$2, d.$2));
}

/// Phases that go round for ever (clouds, rain, waves), written 0..1.
class Rounds {
  Rounds(this._seconds, {Map<String, double> from = const <String, double>{}})
    : _at = <String, double>{...from};

  /// Seconds a round takes, by view model number.
  final Map<String, double> _seconds;

  /// Where each round is; `from` gives its start (0 when left out).
  final Map<String, double> _at;

  void advance(StageLifeFrame frame, {double speed = 1}) {
    _seconds.forEach((String name, double seconds) {
      final double at = ((_at[name] ?? 0) + frame.dt * speed / seconds) % 1;
      frame.numbers[name] = _at[name] = at;
    });
  }
}
