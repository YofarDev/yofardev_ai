import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
const double _meteorMin = 14, _meteorMax = 36, _meteorLength = 1.25;
// Its drawings, and how far (units) from one another two meteors may fall.
const int _meteorDrawings = 20;
const double _meteorSpread = 70;
const double _shuttleMin = 50, _shuttleMax = 120, _shuttleLength = 15;
const int _jetDrawings = 8, _jetPerSecond = 14;
// The sun comes up over the planet, skims along it and goes down again.
const double _sunMin = 55, _sunMax = 110, _sunLength = 24;
// Where it stays under reduced motion, 0..1 along the horizon.
const double _stillSun = .3;
const double _radioMin = 35, _radioMax = 80, _radioLength = 1.9;
// The ship rushes on: how much faster the stars and the clouds go, how long a
// round of the streaks takes, and for how long.
const double _warpSpeed = 22, _warpClouds = 45, _warpRound = 1.4;
const double _warpLength = 5.5;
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

// The sun through the porthole, and the stars that rush past.
const PlaceLight _sunlight = (
  lit: 0xFFFFDDB0,
  shade: 0xFFA8849C,
  rim: 0xFFFFA850,
  rimStrength: 1,
);
const PlaceLight _rushlight = (
  lit: 0xFFD6CFE4,
  shade: 0xFF7F9BE0,
  rim: 0xFF8CC0FF,
  rimStrength: .95,
);

/// The ship's cabin: a planet, its clouds and its aurora in the porthole, the
/// sun that rises over it, meteors, a shuttle that goes by, a radio, a fern,
/// and lamps on a chain.
///
/// Under reduced motion no meteor, no shuttle and no rush, the stars hold still,
/// and the sun only lights up, where it is, when it is touched.
class ShipLife extends CoveringLife implements LampLife {
  ShipLife(int seed) : this._(math.Random(seed));

  ShipLife._(math.Random random)
    : _meteors = Now(random, _meteorMin, _meteorMax, first: 6),
      _shuttles = Now(random, _shuttleMin, _shuttleMax, first: 20),
      _calls = Now(random, _radioMin, _radioMax),
      _suns = Now(random, _sunMin, _sunMax, first: 11),
      _random = random,
      super(
        place: StagePlace.deepSpace,
        opacity: 'bgVaisseau',
        light: _lampOn,
        leftLight: 1,
        touches: const <StageTouch>{
          StageTouch.lamp,
          StageTouch.planet,
          StageTouch.sun,
          StageTouch.shuttle,
          StageTouch.warp,
        },
      );

  final math.Random _random;
  final Now _meteors, _shuttles, _calls, _suns;
  final Passing _meteor = Passing(_meteorLength);
  final Passing _shuttle = Passing(_shuttleLength);
  final Passing _sun = Passing(_sunLength);
  final Rounds _sky = Rounds(<String, double>{'vaisseauEtoiles': 260});
  final Rounds _clouds = Rounds(<String, double>{'vaisseauNuages': 190});
  final Rounds _streaks = Rounds(<String, double>{
    'vaisseauTraits': _warpRound,
  });
  final Shake _chain = Shake(perSecond: .8, fade: .9);
  final LampLight _lamps = LampLight();

  @override
  bool lampOn = true;
  double _pullAge = _pullLength, _radioAge = _radioLength;
  double _warpAge = _warpLength, _meteorX = 0;

  /// How strong the rush and the sun are, 0..1.
  double _rush = 0, _day = 0;

  @override
  void advance(StageLifeFrame frame) {
    _porthole(frame);
    _daylight(frame);
    _light(frame);
    _radio(frame);
    // The rush makes the fern tremble.
    frame.numbers['vaisseauFougere'] =
        (calm ? .3 : 1) *
            (.022 * math.sin(frame.t * .8) +
                .014 * math.sin(frame.t * 1.9 + 1)) +
        .01 * _rush * wander(frame.t * 13, 3);
  }

  void _porthole(StageLifeFrame frame) {
    final double dt = frame.dt;
    final Set<StageTouch> touches = frame.touches;
    // Asked again on the way, the rush holds instead of starting over.
    if (touches.contains(StageTouch.warp) && !calm) {
      _warpAge = _warpAge < _warpLength ? math.min(_warpAge, 1.4) : 0;
    }
    _warpAge = math.min(_warpLength, _warpAge + dt);
    _rush = calm ? 0 : soften(1.9 * bump(_warpAge, _warpLength));
    _sky.advance(frame, speed: calm ? 0 : 1 + _warpSpeed * _rush);
    _clouds.advance(frame, speed: calm ? 0 : 1 + _warpClouds * _rush);
    _streaks.advance(frame, speed: _rush);
    frame.numbers['vaisseauBond'] = _rush;
    // A touch brings a meteor, or the shuttle while one is falling.
    final bool touched = touches.contains(StageTouch.planet);
    if (_shuttles.comes(dt) ||
        touches.contains(StageTouch.shuttle) ||
        (touched && _meteor.going)) {
      if (!calm) _shuttle.start();
      _radioAge = 0;
      frame.sounds.add(StageSound.radio);
    } else if (_meteors.comes(dt) || touched) {
      if (!calm && !_meteor.going) {
        _meteor.start();
        _meteorX = _meteorSpread * (_random.nextDouble() - .5);
      }
    }
    final double falls = _meteor.advance(dt);
    frame.numbers['vaisseauMeteore'] = falls == 0
        ? 0
        : soften(4 * (1 - falls)) * (1 - _rush);
    frame.numbers['vaisseauMeteoreImage'] = (falls * _meteorDrawings)
        .floorToDouble();
    frame.numbers['vaisseauMeteoreX'] = _meteorX;
    final double flies = _shuttle.advance(dt);
    frame.numbers['vaisseauNavette'] = flies;
    // It climbs fast, then levels out.
    frame.numbers['vaisseauNavetteY'] = 1 - math.pow(1 - flies, 1.8).toDouble();
    frame.numbers['vaisseauJet'] =
        (frame.t * _jetPerSecond).floorToDouble() % _jetDrawings;
  }

  /// The sun comes up over the horizon, follows it and goes down.
  void _daylight(StageLifeFrame frame) {
    if (_suns.comes(frame.dt) && !calm ||
        frame.touches.contains(StageTouch.sun)) {
      _sun.start();
    }
    final double k = _sun.advance(frame.dt);
    final double height = math.sin(math.pi * k);
    _day = soften(2.6 * height) * (1 - .8 * _rush);
    final Map<String, double> n = frame.numbers;
    n['vaisseauSoleil'] = _day;
    n['vaisseauSoleilX'] = calm ? _stillSun : k;
    n['vaisseauSoleilY'] = calm ? 1 : soften(1.35 * height);
    n['vaisseauEclat'] = calm ? 0 : .5 + .5 * math.sin(frame.t * 1.7);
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
        (calm ? 0 : .012 * math.sin(frame.t * 1.05)) +
        .02 * _rush * wander(frame.t * 9, 8);
    n['vaisseauLampes'] = k * (_halo + breath) + _surge * surge;
    n['vaisseauNuit'] = 1 - k;
    light = mixLight(
      mixLight(mixLight(_lampOff, _lampOn, k), _sunlight, .85 * _day),
      _rushlight,
      .7 * _rush,
    );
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
