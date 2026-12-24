import 'dart:math' as math;

import 'stage_life_frame.dart';

// ---- settings (lengths in artboard units, durations in seconds, angles in
// radians)
// One breathing cycle.
const double _breathMin = 3.2, _breathMax = 3.9;
const double _bellyX = .06, _bellyY = .018, _lift = 1.7;
const double _weightX = 2.6, _weightRot = .036, _tuck = 4;
// Squash at each change of head, starting this long before it.
const double _squash = 1.5;
const double _anticipation = .1;
const double _gustLow = .45, _gustHigh = .75, _windRot = .065;
const double _puffX = .085, _puffY = .03;
const (double, double) _blinkGap = (2.2, 6.5);
const (double, double) _glanceGap = (8, 17);
const (double, double) _tiltGap = (22, 45);
const (double, double) _puffGap = (20, 40);
const (double, double) _hootGap = (25, 60);
const (double, double) _weightGap = (5, 12);
const (double, double) _tuckGap = (9, 20);
// Between two moves.
const double _rest = .35;
// A touch is waiting: the current move ends faster (but the hoot, which follows
// its sound).
const double _hurry = 2.4;

enum _Kind { blink, glance, turn, tilt, hoot, puff }

/// A move: the heads it shows, and from when.
class _Move {
  _Move(this.kind, this.duration, this.heads);
  final _Kind kind;
  final double duration;

  /// (instant, head 0..5), in order.
  final List<(double, int)> heads;
  double t = 0;

  int get head {
    int k = 0;
    for (final (double at, int i) in heads) {
      if (t >= at) k = i;
    }
    return k;
  }

  /// Short moves let a touch cut them.
  bool get small => kind == _Kind.blink || kind == _Kind.glance;
}

/// The owl: it breathes, shifts from a foot to the other, blinks, looks around,
/// ruffles, takes the wind and hoots.
class OwlLife implements StageLifePart {
  OwlLife([int? seed]) : _random = math.Random(seed) {
    _blink = _pick((1.5, 4));
    _glance = _pick((4, 9));
    _tilt = _pick(_tiltGap);
    _puff = _pick((14, 28));
  }

  final math.Random _random;
  _Move? _move;
  double _pause = 0, _blink = 0, _glance = 0, _tilt = 0, _puff = 0, _hoot = 9;
  double _phase = 0, _period = 3.5;
  double _weightIn = 3, _tuckIn = 7, _tuckEnd = 0, _side = 0;
  double _x = 0, _xv = 0, _tucked = 0, _gust = 0;

  /// Wait before reacting to a crack (< 0: nothing to do).
  double _reflex = -1;
  int _touches = 0;
  bool _asked = false;

  /// 0 to 1: a touch is waiting, the shake dies out instead of growing.
  double _haste = 0;

  double _pick((double, double) range) =>
      range.$1 + _random.nextDouble() * (range.$2 - range.$1);

  void _start(StageLifeFrame frame, _Move move) {
    _move = move;
    switch (move.kind) {
      case _Kind.turn || _Kind.glance:
        frame.events.add(StageLifeEvent.owlTurn);
      case _Kind.hoot:
        frame.events.add(StageLifeEvent.owlHoot);
      case _Kind.blink || _Kind.tilt || _Kind.puff:
        break;
    }
  }

  // ---- the moves
  _Move _blinkMove() => _random.nextDouble() < .22
      ? _Move(_Kind.blink, .55, <(double, int)>[
          (.08, 1),
          (.2, 0),
          (.34, 1),
          (.46, 0),
        ])
      : _Move(_Kind.blink, .28, <(double, int)>[(.08, 1), (.21, 0)]);

  _Move _glanceMove() {
    final double hold = _pick((.5, 1.4));
    return _random.nextBool()
        ? _Move(_Kind.glance, hold + .35, <(double, int)>[
            (.1, 2),
            (.1 + hold, 0),
          ])
        : _Move(_Kind.glance, hold + .6, <(double, int)>[
            (.1, 2),
            (.2, 3),
            (.2 + hold, 2),
            (.3 + hold, 0),
          ]);
  }

  _Move _turnMove() => _Move(_Kind.turn, 2.2, <(double, int)>[
    (.1, 2),
    (.2, 3),
    (1.7, 2),
    (1.82, 1),
    (1.94, 0),
  ]);

  _Move _tiltMove() =>
      _Move(_Kind.tilt, 2.0, <(double, int)>[(.1, 4), (1.55, 1), (1.68, 0)]);

  _Move _hootMove() => _Move(_Kind.hoot, 3.45, <(double, int)>[
    (.1, 5),
    (.83, 0),
    (1.23, 5),
    (1.53, 0),
    (1.67, 5),
    (1.97, 0),
    (2.1, 5),
    (3.1, 1),
    (3.23, 0),
  ]);

  _Move _puffMove() => _Move(_Kind.puff, 2.6, <(double, int)>[
    (.38, 1),
    (1.85, 0),
    (2.12, 1),
    (2.24, 0),
  ]);

  void _choose(StageLifeFrame frame) {
    final _Move? move = _move;
    if (_asked && (move == null || move.small)) {
      _asked = false;
      _start(frame, _touches++ % 3 == 2 ? _tiltMove() : _turnMove());
      return;
    }
    if (move != null || _pause > 0) return;
    if (_hoot <= 0) {
      _hoot = _pick(_hootGap);
      _start(frame, _hootMove());
      frame.sounds.add(StageSound.owl);
    } else if (_puff <= 0) {
      _puff = _pick(_puffGap);
      _start(frame, _puffMove());
    } else if (_reflex == 0) {
      _reflex = -1;
      _start(frame, _random.nextDouble() < .55 ? _blinkMove() : _glanceMove());
    } else if (_tilt <= 0) {
      _tilt = _pick(_tiltGap);
      _start(frame, _tiltMove());
    } else if (_glance <= 0) {
      _glance = _pick(_glanceGap);
      _start(frame, _glanceMove());
    } else if (_blink <= 0) {
      _blink = _pick(_blinkGap);
      _start(frame, _blinkMove());
    }
  }

  /// Squash around a change of head, [d] after it: it rises before, then falls
  /// and bounces a little.
  static double _bounce(double d) {
    if (d <= -_anticipation || d >= .3) return 0;
    if (d < 0) {
      return math.sin(math.pi / 2 * (d + _anticipation) / _anticipation);
    }
    return math.cos(d / .3 * math.pi * 1.5) * math.pow(1 - d / .3, 1.5);
  }

  /// 0 before [a], 1 after [b], smooth in between.
  static double _ease(double a, double b, double x) {
    final double t = ((x - a) / (b - a)).clamp(0, 1).toDouble();
    return t * t * (3 - 2 * t);
  }

  @override
  void advance(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (frame.touches.contains(StageTouch.owl)) _asked = true;
    _blink -= dt;
    _glance -= dt;
    _tilt -= dt;
    _puff -= dt;
    _hoot -= dt;
    _pause -= dt;

    // A crack: half of the time it notices it a moment later, unless busy.
    if (frame.events.contains(StageLifeEvent.fireCrack) &&
        _reflex < 0 &&
        _move == null &&
        _random.nextDouble() < .5) {
      _reflex = _pick((.15, .35));
    }
    if (_reflex > 0) {
      _reflex = math.max(0, _reflex - dt);
    } else if (_reflex == 0 && _move != null) {
      _reflex = -1;
    }

    _haste = glide(_haste, _asked ? 1 : 0, 14, dt);
    _Move? move = _move;
    if (move != null) {
      move.t += move.kind == _Kind.hoot ? dt : dt * (1 + (_hurry - 1) * _haste);
      if (move.t >= move.duration) {
        _move = null;
        _pause = _rest;
      }
    }
    _choose(frame);
    move = _move;

    // ---- breathing
    _phase += dt / _period;
    if (_phase >= 1) {
      _phase -= 1;
      _period = _pick((_breathMin, _breathMax));
    }
    final double breath = .5 - .5 * math.cos(2 * math.pi * _phase);

    // ---- posture: weight from a side to the other (spring), head tucked in
    // now and then
    _weightIn -= dt;
    if (_weightIn <= 0) {
      _weightIn = _pick(_weightGap);
      final double before = _side;
      do {
        _side = (_random.nextInt(3) - 1).toDouble();
      } while (_side == before);
    }
    _xv += ((_side - _x) * 22 - _xv * 7.5) * dt;
    _x += _xv * dt;
    _tuckIn -= dt;
    if (_tuckIn <= 0) {
      _tuckIn = _pick(_tuckGap);
      _tuckEnd = frame.t + _pick((1.2, 3));
    }
    _tucked = glide(_tucked, frame.t < _tuckEnd ? 1 : 0, 4, dt);

    // ---- wind: it huddles and leans against the gust (blowing to the right)
    _gust = glide(_gust, _ease(_gustLow, _gustHigh, frame.wind), 3.5, dt);
    final double shiver =
        _gust * math.sin(frame.t * 11.3) * math.sin(frame.t * 3.1);

    double x = _x * _weightX - .8 * _gust;
    final double y = -_lift * breath + 1.6 * _gust;
    double rot = _x * _weightRot - _windRot * _gust + .006 * shiver;
    double sx = 1 + .012 * _gust, sy = 1 - .022 * _gust;
    double tx = -.9 * _gust;
    double ty = _tuck * _tucked + 2.2 * _gust - .3 * breath;
    double trot = -_x * .014 + .012 * shiver;
    double tsx = 1, tsy = 1;

    // ---- the current move
    int head = 0;
    if (move != null) {
      final double t = move.t;
      head = move.head;
      int before = 0;
      double squash = 0;
      for (final (double at, int i) in move.heads) {
        final double strength = i == 1 || before == 1
            ? .45
            : 1; // a blink is discreet
        squash += strength * _bounce(t - at);
        before = i;
      }
      squash = squash.clamp(-1, 1.2).toDouble();
      ty += _squash * squash;
      sy -= .008 * squash;
      sx += .006 * squash;
      switch (move.kind) {
        case _Kind.turn:
          final double k = _ease(0, .35, t) * (1 - _ease(1.7, 2.15, t));
          tx -= 1.6 * k;
          trot -= .025 * k;
        case _Kind.glance:
          tx -=
              .8 *
              _ease(0, .25, t) *
              (1 - _ease(move.duration - .3, move.duration, t));
        case _Kind.tilt:
          final double k = _ease(.05, .3, t) * (1 - _ease(1.55, 1.95, t));
          trot -= .045 * k;
          ty += .8 * k;
        case _Kind.hoot:
          // The chest pushes at each "hoo".
          final double hoo =
              _ease(.05, .25, t) * (1 - _ease(.7, .95, t)) +
              _ease(1.15, 1.3, t) * (1 - _ease(1.45, 1.65, t)) +
              _ease(1.6, 1.75, t) * (1 - _ease(1.9, 2.05, t)) +
              _ease(2.05, 2.3, t) * (1 - _ease(2.9, 3.2, t));
          sx += .03 * hoo;
          sy += .014 * hoo;
          ty -= 1.4 * hoo;
        case _Kind.puff:
          // Puffs up (0 - .55), shakes (.55 - 1.7), settles with a slight dip
          // (1.7 - 2.6).
          final double k =
              _ease(0, .55, t) * (1 - _ease(1.7, 2.15, t)) -
              .22 * math.sin(math.pi * _ease(1.95, 2.6, t));
          final double shake =
              _ease(.55, .75, t) * (1 - _ease(1.35, 1.7, t)) * (1 - _haste);
          final double a = 2 * math.pi * 6.5 * (t - .55);
          sx += _puffX * k + .022 * shake * math.sin(2 * a);
          sy += _puffY * k;
          tsx += .045 * k;
          tsy += .025 * k;
          ty += 2.4 * math.max(0, k);
          x += 2.2 * shake * math.sin(a);
          rot += .038 * shake * math.sin(a);
          trot -= .08 * shake * math.sin(a - 1.1);
        case _Kind.blink:
          break;
      }
    }

    final Map<String, double> n = frame.numbers;
    n['hibou_x'] = x;
    n['hibou_y'] = y;
    n['hibou_rot'] = rot;
    n['hibou_sx'] = sx;
    n['hibou_sy'] = sy;
    n['hibou_vx'] = 1 + _bellyX * breath;
    n['hibou_vy'] = 1 + _bellyY * breath;
    n['hibou_tx'] = tx;
    n['hibou_ty'] = ty;
    n['hibou_trot'] = trot;
    n['hibou_tsx'] = tsx;
    n['hibou_tsy'] = tsy;
    n['hibou_cache'] = head == 0 ? 1 : .86;
    for (int i = 1; i <= 5; i++) {
      n['hibou_t$i'] = head == i ? 1 : 0;
    }
  }
}
