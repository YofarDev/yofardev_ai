import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
const double _halo = .62, _haloBreath = .03, _surge = .3;
// A storm that stays far away: a flash now and then, its thunder later.
const double _stormMin = 13, _stormMax = 30;
const double _thunderMin = .7, _thunderMax = 1.9;
const double _flashLength = 1.1, _boltLength = .34;
const int _boltCount = 3;
// The clock: one swing each way per second; a touch makes it strike and sends
// the hands once round.
const double _swingLength = 2, _strikeLength = 3.2, _spinLength = 1.7;
const double _restSwing = .72;

const PlaceLight _lampOn = (
  lit: 0xFFF6D3B2,
  shade: 0xFF7A83AE,
  rim: 0xFFFFC272,
  rimStrength: .74,
);
const PlaceLight _lampOff = (
  lit: 0xFF7F90C6,
  shade: 0xFFB2BCE2,
  rim: 0xFF6F96E0,
  rimStrength: .34,
);
const PlaceLight _lightning = (
  lit: 0xFFE2ECFF,
  shade: 0xFF8FA2D4,
  rim: 0xFFF4F8FF,
  rimStrength: 1,
);

/// The library on a stormy night: rain and clouds behind the glass, lightning
/// that lights the room up, the lamp, and a clock that tells the time.
///
/// Under reduced motion no flash and no spinning hands: the thunder rolls far
/// away, the clouds stay still and the rain falls slowly.
class LibraryLife extends CoveringLife implements LampLife {
  LibraryLife(int seed, {DateTime Function()? clock})
    : this._(math.Random(seed), clock ?? DateTime.now);

  LibraryLife._(this._random, this._clock)
    : _storm = Now(_random, _stormMin, _stormMax, first: 5),
      super(
        place: StagePlace.library,
        opacity: 'bgBiblio',
        light: _lampOn,
        touches: const <StageTouch>{
          StageTouch.lamp,
          StageTouch.clock,
          StageTouch.storm,
        },
      );

  final math.Random _random;
  final DateTime Function() _clock;
  final Now _storm;
  final Rounds _rain = Rounds(<String, double>{'pluieA': .85, 'pluieB': .6});
  final Rounds _clouds = Rounds(<String, double>{
    'biblioNuagesA': 120,
    'biblioNuagesB': 75,
  });

  @override
  bool lampOn = true;
  final LampLight _lamp = LampLight();
  double _flashAge = _flashLength;
  double _thunderIn = 0;
  double _struckAge = _strikeLength;

  @override
  void advance(StageLifeFrame frame) {
    _rain.advance(frame, speed: calm ? .4 : 1);
    _clouds.advance(frame, speed: calm ? 0 : .6 + frame.wind);
    final double lamp = _lampLight(frame);
    final double flash = _lightningFlash(frame);
    light = mixLight(mixLight(_lampOff, _lampOn, lamp), _lightning, flash);
    _tellTime(frame);
  }

  double _lampLight(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.lamp)) {
      lampOn = !lampOn;
      if (lampOn && !calm) _lamp.surge();
      frame.sounds.add(StageSound.lamp);
    }
    final (level: double k, surge: double surge) = _lamp.advance(
      frame.dt,
      on: lampOn,
    );
    final double breath = calm ? 0 : _haloBreath * math.sin(frame.t * 1.3);
    frame.numbers['biblioLampe'] = k;
    frame.numbers['biblioHalo'] = (k * (_halo + breath) + _surge * surge)
        .clamp(0, 1)
        .toDouble();
    return k;
  }

  /// Two flashes close together, then the dark; the thunder comes after.
  double _lightningFlash(StageLifeFrame frame) {
    final Map<String, double> n = frame.numbers;
    // One flash at a time: teased, the sky must not start to strobe.
    if (frame.touches.contains(StageTouch.storm) && _flashAge >= _flashLength) {
      _storm.hurry();
    }
    if (_storm.comes(frame.dt)) {
      _flashAge = 0;
      _thunderIn =
          _thunderMin + (_thunderMax - _thunderMin) * _random.nextDouble();
      n['foudre'] = _random.nextInt(_boltCount).toDouble();
      if (!calm) {
        frame
          ..thunderWait = _thunderIn
          ..events.add(StageLifeEvent.lightning);
      }
    }
    n.putIfAbsent('foudre', () => 0);
    if (_thunderIn > 0) {
      _thunderIn -= frame.dt;
      if (_thunderIn <= 0) frame.sounds.add(StageSound.thunder);
    }
    _flashAge = math.min(_flashLength, _flashAge + frame.dt);
    final double a = _flashAge;
    if (calm || a >= _flashLength) {
      n['eclair'] = n['foudreVue'] = 0;
      return 0;
    }
    final double flash = a < .14
        ? .85 * math.exp(-a * 9)
        : math.exp(-(a - .14) * 4.6) * (1 - soften((a - .8) / .3));
    n['eclair'] = flash;
    n['foudreVue'] = a < _boltLength ? math.min(1, flash * 1.6) : 0;
    return flash;
  }

  void _tellTime(StageLifeFrame frame) {
    final Map<String, double> n = frame.numbers;
    if (frame.touches.contains(StageTouch.clock) &&
        _struckAge >= _strikeLength) {
      _struckAge = 0;
      frame.sounds.add(StageSound.chime);
    }
    _struckAge = math.min(_strikeLength, _struckAge + frame.dt);
    final double struck = calm ? 0 : bump(_struckAge, _strikeLength);
    final double swing = calm ? .3 : _restSwing + (1 - _restSwing) * struck;
    n['biblioBalancier'] =
        swing * math.sin(2 * math.pi * frame.t / _swingLength);

    final DateTime now = _clock();
    final double minutes = now.minute + now.second / 60;
    final double spin = calm ? 0 : soften(_struckAge / _spinLength);
    n['biblioMinute'] = (minutes / 60 + spin) % 1;
    n['biblioHeure'] = ((now.hour % 12) / 12 + minutes / 720) % 1;
  }
}
