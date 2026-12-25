import 'dart:math' as math;

import '../../../../../core/models/avatar_config.dart';
import 'stage_life_frame.dart';

// ---- a change of costume: the avatar goes dark, comes back dressed
const double _darken = .22, _lighten = .45, _darkness = .94;
const int _night = 0xFF0B0A14;
// How fast the glow follows the speech, and leaves.
const double _voiceIn = 18, _voiceOut = 7;

// ---- RoboCop
// The head goes from pose to pose: how far it lets the look drift before it
// moves, and how long it holds still between two moves.
const double _headStep = .07, _headRest = .16, _headRestGesture = .02;
const double _moveMin = .09, _movePerUnit = .28;
const double _servoFrom = .15, _servoGap = 2.2, _servoGapSpeaking = 4;
const double _armTime = .42, _armMin = 4, _armMax = 9;
const double _scanPeriod = 3.4, _scanPeriodSpeaking = 1.3;
const double _metalBreath = .25;

// ---- a glint of light: on a chest plate or an emblem, and on the glasses
const double _sheenTime = 1.5, _sheenMin = 6, _sheenMax = 12;
const double _glintTime = 1.1, _glintMin = 9, _glintMax = 20;

// ---- Batman
const double _capeRise = 2.2;

// ---- Singularity
const int _voidLit = 0xFF2C208F, _voidShade = 0xFF8A80D8, _voidRim = 0xFFFF5AE6;
const double _voidRimStrength = .8;
const double _surgeTime = 1.4, _surgeMin = 7, _surgeMax = 14;

/// A joint moved by a motor: it leaves at once, stops dead, and holds.
class _Servo {
  double at = 0, _from = 0, _to = 0, _age = 1, _time = 1;

  void go(double target, double time) {
    _from = at;
    _to = target;
    _age = 0;
    _time = time;
  }

  void put(double value) {
    at = _from = _to = value;
    _age = _time;
  }

  double get target => _to;

  void advance(double dt) {
    _age += dt;
    final double u = (_age / _time).clamp(0, 1).toDouble();
    at = _from + (_to - _from) * u * u * (3 - 2 * u);
  }
}

/// What the avatar wears, and how it lives: RoboCop moves by steps and scans,
/// Batman's cape takes the wind, the Singularity shimmers.
///
/// Runs last, over the finished frame: it changes the light on the avatar and
/// RoboCop's head. The numbers of a costume that is not worn are not written:
/// the file neither draws nor computes it.
class CostumeLife {
  CostumeLife([int? seed]) : _random = math.Random(seed) {
    _nextArm = _between(1, 3);
    _nextSheen = _between(2, 5);
    _nextSurge = _between(3, 7);
    _nextGlint = _between(4, 9);
  }

  final math.Random _random;

  /// Reduced motion: no scan, sheen, drift or pulse, and no fade on a change.
  bool calm = false;

  // ---- change
  AvatarCostume _worn = AvatarCostume.none, _next = AvatarCostume.none;
  double _dark = 0;

  double _voice = 0;

  // ---- glints
  double _nextSheen = 3, _sheen = 9;
  double _nextGlint = 5, _glint = 9;

  // ---- RoboCop
  final _Servo _headX = _Servo(), _headY = _Servo();
  final _Servo _armLeft = _Servo(), _armRight = _Servo();
  bool _headKnown = false;
  double _sinceMove = 9, _moving = 0, _sinceServo = 9;
  double _nextArm = 2, _scan = 0;
  double _greeting = 0;

  // ---- Batman
  double _spread = 0, _spreadFor = 0;

  // ---- Singularity
  double _nextSurge = 5, _surge = 9;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  /// The costume on screen. During a change, the old one until the avatar is
  /// dark.
  AvatarCostume get worn => _worn;

  /// Whether the costume hides the arm the drawn salute raises.
  bool get hidesSalute =>
      _worn == AvatarCostume.batman || _worn == AvatarCostume.robocop;

  /// Puts [costume] on; one that is not drawn is the everyday clothes. [now]
  /// skips the change (the first frame).
  void wear(AvatarCostume costume, {bool now = false}) {
    _next = costume.onStage;
    if (now) {
      _worn = _next;
      _dark = 0;
      _headKnown = false;
    }
  }

  /// The costume's own hello, when it cannot raise the arm.
  void greet() {
    switch (_worn) {
      case AvatarCostume.robocop:
        _armRight.go(-1, .3);
        _greeting = .9;
        _nextArm = _between(_armMin, _armMax);
      case AvatarCostume.batman:
        _spreadFor = 1.2;
      case _:
        break;
    }
  }

  void advance(
    StageLifeFrame frame, {
    required bool speaking,
    bool gesturing = false,
  }) {
    final double dt = frame.dt;
    final Map<String, double> n = frame.numbers;
    _change(frame, dt);
    final bool sounding = speaking && (n['viseme'] ?? 0) != 0;
    _voice = glide(
      _voice,
      sounding ? 1 : 0,
      sounding ? _voiceIn : _voiceOut,
      dt,
    );

    final bool robot = _worn == AvatarCostume.robocop;
    final bool bat = _worn == AvatarCostume.batman;
    final bool space = _worn == AvatarCostume.singularity;
    n['tenue_corps'] = bat ? 1 : (robot ? 2 : 0);
    n['tenue_robot'] = robot ? 1 : 0;
    n['tenue_espace'] = space ? 1 : 0;
    n['tenue_visage'] = bat || robot ? 0 : 1;
    n['tenue_voix'] = _voice;
    if (robot) {
      _robocop(frame, dt, speaking: speaking, gesturing: gesturing);
    }
    if (bat) _batman(frame, dt);
    if (robot || bat) _shine(n, dt);
    if (!robot && !bat) _glasses(n, dt);
    if (space) _singularity(frame, dt);
    _dim(frame);
  }

  void _change(StageLifeFrame frame, double dt) {
    if (_next == _worn) {
      _dark = math.max(0, _dark - dt / _lighten);
      return;
    }
    _dark += dt / _darken;
    if (!calm && _dark < 1) return;
    _dark = calm ? 0 : 1;
    _worn = _next;
    _headKnown = false;
    frame.sounds.add(StageSound.cloth);
    // It shows what it can do as the light comes back.
    _nextSheen = .35;
    _nextSurge = .2;
    if (_worn == AvatarCostume.batman) _spreadFor = 1.4;
  }

  void _dim(StageLifeFrame frame) {
    if (_dark <= 0) return;
    final double k = _dark * _dark * (3 - 2 * _dark) * _darkness;
    for (final String name in const <String>['cLit', 'cShade']) {
      frame.colors[name] = mixColor(frame.colors[name]!, _night, k);
    }
  }

  // ================= glints

  /// The light crosses RoboCop's chest, or Batman's emblem.
  void _shine(Map<String, double> n, double dt) {
    _nextSheen -= dt;
    _sheen += dt / _sheenTime;
    if (_nextSheen <= 0) {
      _nextSheen = _between(_sheenMin, _sheenMax);
      _sheen = 0;
    }
    n['tenue_reflet'] = calm || _sheen >= 1 ? -1 : -1 + 2 * _sheen;
  }

  /// The light crosses the glasses.
  void _glasses(Map<String, double> n, double dt) {
    _nextGlint -= dt;
    _glint += dt / _glintTime;
    if (_nextGlint <= 0) {
      _nextGlint = _between(_glintMin, _glintMax);
      _glint = 0;
    }
    n['lunettes_reflet'] = calm || _glint >= 1 ? -1 : -1 + 2 * _glint;
  }

  // ================= RoboCop

  void _robocop(
    StageLifeFrame frame,
    double dt, {
    required bool speaking,
    required bool gesturing,
  }) {
    final Map<String, double> n = frame.numbers;
    _turnHead(
      frame,
      dt,
      rest: gesturing ? _headRestGesture : _headRest,
      servoGap: speaking ? _servoGapSpeaking : _servoGap,
    );
    n['roll'] = 0;
    n['avatar_souffle'] = n['avatar_souffle']! * _metalBreath;

    _greeting -= dt;
    _nextArm -= dt;
    if (_greeting <= 0 && _greeting + dt > 0) _armRight.go(0, _armTime);
    if (_nextArm <= 0 && _greeting <= 0) {
      final double reach = calm ? .25 : (speaking ? .8 : .5);
      _nextArm = _between(_armMin, _armMax) * (speaking ? .5 : 1);
      (_random.nextBool() ? _armLeft : _armRight).go(
        _between(-reach, reach),
        _armTime,
      );
    }
    _armLeft.advance(dt);
    _armRight.advance(dt);
    n['tenue_bras_g'] = _armLeft.at;
    n['tenue_bras_d'] = _armRight.at;

    _scan += dt / (speaking ? _scanPeriodSpeaking : _scanPeriod);
    _scan -= _scan.floorToDouble();
    n['tenue_balayage'] = calm ? 0 : math.sin(2 * math.pi * _scan);
    n['tenue_voyant'] = .72 + .28 * _voice;
  }

  void _turnHead(
    StageLifeFrame frame,
    double dt, {
    required double rest,
    required double servoGap,
  }) {
    final Map<String, double> n = frame.numbers;
    final double x = n['lookX']!, y = n['lookY']!;
    if (!_headKnown) {
      _headKnown = true;
      _headX.put(x);
      _headY.put(y);
    }
    _sinceMove += dt;
    _sinceServo += dt;
    final double far = math.max(
      (x - _headX.target).abs(),
      (y - _headY.target).abs(),
    );
    if (far > _headStep && _sinceMove >= _moving + rest) {
      _moving = _moveMin + _movePerUnit * far;
      _headX.go(x, _moving);
      _headY.go(y, _moving);
      _sinceMove = 0;
      if (far > _servoFrom && _sinceServo > servoGap) {
        _sinceServo = 0;
        frame.sounds.add(StageSound.servo);
      }
    }
    _headX.advance(dt);
    _headY.advance(dt);
    n['lookX'] = _headX.at;
    n['lookY'] = _headY.at;
  }

  // ================= Batman

  void _batman(StageLifeFrame frame, double dt) {
    _spreadFor -= dt;
    _spread = glide(_spread, _spreadFor > 0 ? 1 : 0, 4, dt);
    // A heavy cloth: always a slow swell, and the gusts lift it.
    final double wind = frame.wind;
    final double swell = calm ? 0 : .10 + .30 * wind;
    final double lift = math.max(0, wind - .4) * (calm ? 0 : .9);
    double edge(double speed, double phase) =>
        swell * math.sin(frame.t * speed + phase) +
        lift * (.7 + .3 * math.sin(frame.t * _capeRise * speed + phase));
    // Outwards is to the left on the left edge, to the right on the other.
    double out(double value) => (value + _spread * .8).clamp(-1, 1).toDouble();
    frame.numbers['tenue_cape_g'] = -out(edge(1.25, 0));
    frame.numbers['tenue_cape_d'] = out(edge(1.05, 1.9));
  }

  // ================= the Singularity

  void _singularity(StageLifeFrame frame, double dt) {
    final Map<String, double> n = frame.numbers;
    final double t = frame.t;
    frame.colors['cLit'] = _voidLit;
    frame.colors['cShade'] = _voidShade;
    frame.colors['cRim'] = _voidRim;
    n['rimA'] = _voidRimStrength;
    if (calm) {
      n['tenue_halo'] = .7;
      n['tenue_derive_x'] = n['tenue_derive_y'] = 0;
      for (int i = 0; i < 3; i++) {
        n['tenue_etoiles$i'] = 1;
      }
      return;
    }
    // Now and then a surge runs through it: the outline and the stars flare.
    _nextSurge -= dt;
    _surge += dt / _surgeTime;
    if (_nextSurge <= 0) {
      _nextSurge = _between(_surgeMin, _surgeMax);
      _surge = 0;
    }
    final double flare = _surge >= 1
        ? 0
        : math.pow(math.sin(math.pi * math.sqrt(_surge)), 2).toDouble();
    final double pulse = .52 + .16 * math.sin(t * 1.5);
    n['tenue_halo'] = math.min(1, pulse + .22 * _voice + .5 * flare);
    n['tenue_derive_x'] = math.sin(t * .31);
    n['tenue_derive_y'] = math.sin(t * .23 + 1.1);
    for (int i = 0; i < 3; i++) {
      final double wave = .5 + .5 * math.sin(t * (1.7 + i * .6) + i * 2.1);
      n['tenue_etoiles$i'] = math.min(1, .15 + .85 * wave * wave + flare);
    }
  }
}
