import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
const double _meteorMin = 14, _meteorMax = 36, _meteorLength = 1.15;
const double _shuttleMin = 50, _shuttleMax = 120, _shuttleLength = 17;
const double _radioMin = 35, _radioMax = 80, _radioLength = 1.9;
// The ship rushes on: how much faster the stars go, and for how long.
const double _warpSpeed = 22, _warpLength = 5;
// The chain comes down (units) under the finger, then swings.
const double _pull = 15, _pullLength = .34;
const double _swing = .16;
const double _halo = .6, _surge = .3;

const PlaceLight _lampOn = (
  lit: 0xFFF7D9BE,
  shade: 0xFF7C8CBA,
  rim: 0xFFFFC284,
  rimStrength: .68,
);
// Only the planet lights the cabin, from behind.
const PlaceLight _lampOff = (
  lit: 0xFF7591C4,
  shade: 0xFFA0BCE4,
  rim: 0xFF7CCBF4,
  rimStrength: .62,
);

/// The ship's cabin: a planet and its clouds in the porthole, meteors, a
/// shuttle that goes by, a radio, a fern, and lamps on a chain.
///
/// Under reduced motion no meteor, no shuttle and no rush, and the stars hold
/// still.
class ShipLife extends CoveringLife implements LampLife {
  ShipLife(int seed) : this._(math.Random(seed));

  ShipLife._(math.Random random)
    : _meteors = Now(random, _meteorMin, _meteorMax, first: 6),
      _shuttles = Now(random, _shuttleMin, _shuttleMax, first: 20),
      _calls = Now(random, _radioMin, _radioMax),
      super(
        place: StagePlace.deepSpace,
        opacity: 'bgVaisseau',
        light: _lampOn,
        leftLight: 1,
        touches: const <StageTouch>{
          StageTouch.lamp,
          StageTouch.planet,
          StageTouch.shuttle,
          StageTouch.warp,
        },
      );

  final Now _meteors, _shuttles, _calls;
  final Passing _meteor = Passing(_meteorLength);
  final Passing _shuttle = Passing(_shuttleLength);
  final Rounds _sky = Rounds(<String, double>{
    'vaisseauEtoiles': 260,
    'vaisseauNuages': 190,
  });
  final Shake _chain = Shake(perSecond: .8, fade: .9);
  final LampLight _lamps = LampLight();

  @override
  bool lampOn = true;
  double _pullAge = _pullLength, _radioAge = _radioLength;
  double _warpAge = _warpLength;

  @override
  void advance(StageLifeFrame frame) {
    _porthole(frame);
    _light(frame);
    _radio(frame);
    frame.numbers['vaisseauFougere'] =
        (calm ? .3 : 1) *
        (.022 * math.sin(frame.t * .8) + .014 * math.sin(frame.t * 1.9 + 1));
  }

  void _porthole(StageLifeFrame frame) {
    final double dt = frame.dt;
    final Set<StageTouch> touches = frame.touches;
    if (touches.contains(StageTouch.warp)) _warpAge = 0;
    _warpAge = math.min(_warpLength, _warpAge + dt);
    final double rush = soften(1.5 * bump(_warpAge, _warpLength));
    _sky.advance(frame, speed: calm ? 0 : 1 + _warpSpeed * rush);
    // A touch brings a meteor, or the shuttle while one is falling.
    final bool touched = touches.contains(StageTouch.planet);
    if (_shuttles.comes(dt) ||
        touches.contains(StageTouch.shuttle) ||
        (touched && _meteor.going)) {
      if (!calm) _shuttle.start();
      _radioAge = 0;
      frame.sounds.add(StageSound.radio);
    } else if (_meteors.comes(dt) || touched) {
      if (!calm) _meteor.start();
    }
    final double falls = _meteor.advance(dt);
    frame.numbers['vaisseauMeteore'] = falls == 0
        ? 0
        : soften(2 * bump(falls, 1));
    frame.numbers['vaisseauMeteoreT'] = falls;
    frame.numbers['vaisseauNavette'] = _shuttle.advance(dt);
  }

  void _light(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (frame.touches.contains(StageTouch.lamp)) {
      lampOn = !lampOn;
      _pullAge = 0;
      _chain.start(calm ? .3 : 1);
      if (lampOn && !calm) _lamps.surge();
      frame.sounds.add(StageSound.click);
    }
    _pullAge = math.min(_pullLength, _pullAge + dt);
    final (level: double k, surge: double surge) = _lamps.advance(
      dt,
      on: lampOn,
    );
    final double breath = calm ? 0 : .025 * math.sin(frame.t * 1.2);
    final Map<String, double> n = frame.numbers;
    n['vaisseauChaineY'] = _pull * bump(_pullAge, _pullLength);
    n['vaisseauChaine'] =
        _swing * _chain.advance(dt) +
        (calm ? 0 : .012 * math.sin(frame.t * 1.05));
    n['vaisseauLampes'] = k * (_halo + breath) + _surge * surge;
    n['vaisseauNuit'] = 1 - k;
    light = mixLight(_lampOff, _lampOn, k);
  }

  void _radio(StageLifeFrame frame) {
    if (_calls.comes(frame.dt)) {
      _radioAge = 0;
      frame.sounds.add(StageSound.radio);
    }
    _radioAge = math.min(_radioLength, _radioAge + frame.dt);
    frame.numbers['vaisseauRadio'] = soften(2 * bump(_radioAge, _radioLength));
  }
}
