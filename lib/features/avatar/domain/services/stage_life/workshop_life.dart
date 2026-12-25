import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
const double _seaplaneMin = 35, _seaplaneMax = 90, _seaplaneLength = 13;
const double _gullsMin = 20, _gullsMax = 55, _gullsLength = 15;
// The propeller of the hanging plane, thrown by hand: radians per second, how
// fast it slows down, and the speeds between which the blades blur.
const double _throw = 62, _slows = 1.05;
const double _sharp = 9, _blurred = 26;
const double _balance = .012, _pushed = .032;
const double _halo = .6, _sunLevel = .8;

const PlaceLight _sunset = (
  lit: 0xFFF6D2AC,
  shade: 0xFF8C7F9C,
  rim: 0xFFFFD894,
  rimStrength: .86,
);

/// The seaplane workshop at the end of the day: a red plane that hangs from the
/// beams and whose propeller turns when it is touched, the sea in the doorway,
/// a seaplane and gulls that go by.
///
/// Under reduced motion the propeller only takes a slow turn and nothing goes
/// by.
class WorkshopLife extends CoveringLife {
  WorkshopLife(int seed) : this._(math.Random(seed));

  WorkshopLife._(math.Random random)
    : _seaplanes = Now(random, _seaplaneMin, _seaplaneMax, first: 12),
      _flocks = Now(random, _gullsMin, _gullsMax, first: 4),
      super(
        place: StagePlace.workshop,
        opacity: 'bgAtelier',
        light: _sunset,
        touches: const <StageTouch>{
          StageTouch.plane,
          StageTouch.sky,
          StageTouch.seagull,
        },
      );

  final Now _seaplanes, _flocks;
  final Passing _seaplane = Passing(_seaplaneLength);
  final Passing _gulls = Passing(_gullsLength);
  final Rounds _clouds = Rounds(<String, double>{'atelierNuages': 160});
  final Shake _push = Shake(perSecond: .42, fade: .45);

  double _angle = 0, _speed = 0;

  @override
  void advance(StageLifeFrame frame) {
    _clouds.advance(frame, speed: calm ? 0 : .6 + frame.wind);
    _doorway(frame);
    _plane(frame);
    final double t = frame.t;
    final double moves = calm ? .3 : 1;
    final Map<String, double> n = frame.numbers;
    n['atelierSoleil'] =
        _sunLevel +
        moves * (.08 * math.sin(t * .37) + .04 * math.sin(t * .93 + 1));
    n['atelierPoussiere'] = .8;
    n['atelierLampe'] = calm ? _halo : _halo + .06 * flicker(t * .8);
  }

  void _doorway(StageLifeFrame frame) {
    final double dt = frame.dt;
    final Set<StageTouch> touches = frame.touches;
    // A touch brings the seaplane, or the gulls when it is already there.
    final bool sky = touches.contains(StageTouch.sky);
    if (touches.contains(StageTouch.seagull) || (sky && _seaplane.going)) {
      frame.sounds.add(StageSound.gull);
      if (!calm) _gulls.start();
    } else if (sky && !calm) {
      _seaplane.start();
    }
    if (_seaplanes.comes(dt) && !calm) _seaplane.start();
    if (_flocks.comes(dt) && !calm) _gulls.start();
    frame.numbers['atelierVol'] = _seaplane.advance(dt);
    frame.numbers['atelierMouettes'] = _gulls.advance(dt);
  }

  void _plane(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (frame.touches.contains(StageTouch.plane)) {
      frame.sounds.add(StageSound.propeller);
      _speed = calm ? 2 : _throw;
      _push.start(calm ? .2 : 1);
    }
    _speed *= math.exp(-dt * _slows);
    if (_speed < .05) _speed = 0;
    _angle = (_angle + _speed * dt) % (2 * math.pi);
    final Map<String, double> n = frame.numbers;
    n['atelierHelice'] = _angle;
    n['atelierFlou'] = soften((_speed - _sharp) / (_blurred - _sharp));
    n['atelierBalance'] =
        (calm ? .3 : 1) *
            _balance *
            (.5 + frame.wind) *
            math.sin(frame.t * .85) +
        _pushed * _push.advance(dt);
  }
}
