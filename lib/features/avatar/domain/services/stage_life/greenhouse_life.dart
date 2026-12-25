import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
// A drop that gathers above the basin, falls (px/s²) and spreads in rings.
const double _dropMin = 9, _dropMax = 20;
const double _dropTop = 470, _basin = 846, _gravity = 1500;
const double _ringLength = 1.7, _secondRing = .28;
// The butterfly: in, onto the pot, out.
const double _visitMin = 25, _visitMax = 65;
const Spot _perch = (590, 204);
const double _inLength = 6.5, _restLength = 5.5, _outLength = 5;
const double _halo = .6;

const PlaceLight _bulbOn = (
  lit: 0xFFF1E6C6,
  shade: 0xFF7C9E92,
  rim: 0xFFFFDC98,
  rimStrength: .66,
);
const PlaceLight _bulbOff = (
  lit: 0xFFCDD0C0,
  shade: 0xFF7A8E93,
  rim: 0xFFC2EAD4,
  rimStrength: .42,
);

/// The greenhouse under the rain: mist, ivy and big leaves that sway, a pot
/// that hangs with its bulb, drops in a basin, a butterfly now and then.
///
/// Under reduced motion no butterfly, and everything sways very little.
class GreenhouseLife extends CoveringLife implements LampLife {
  GreenhouseLife(int seed) : this._(math.Random(seed));

  GreenhouseLife._(math.Random random)
    : _drops = Now(random, _dropMin, _dropMax, first: 3),
      _visits = Now(random, _visitMin, _visitMax, first: 6),
      super(
        place: StagePlace.greenhouse,
        opacity: 'bgSerre',
        light: _bulbOn,
        touches: const <StageTouch>{
          StageTouch.lamp,
          StageTouch.plant,
          StageTouch.water,
        },
      );

  final Now _drops, _visits;
  final Rounds _rain = Rounds(<String, double>{'pluieA': 1, 'pluieB': .72});
  final Passing _visit = Passing(_inLength + _restLength + _outLength);
  final Shake _leaves = Shake(perSecond: 1.7, fade: 1.5);
  final Shake _pot = Shake(perSecond: .62, fade: .7);
  final LampLight _bulb = LampLight();

  @override
  bool lampOn = true;

  /// Since the drop let go, or -1.
  double _dropAge = -1;
  double _ringAge = _ringLength + _secondRing;

  @override
  void advance(StageLifeFrame frame) {
    _rain.advance(frame, speed: calm ? .4 : 1);
    _air(frame);
    _light(frame);
    _water(frame);
    _butterfly(frame);
  }

  void _air(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.plant)) {
      _leaves.start(calm ? .2 : 1);
      frame.sounds.add(StageSound.leaves);
    }
    final double shake = _leaves.advance(frame.dt);
    final double t = frame.t, moves = calm ? .3 : 1;
    final Map<String, double> n = frame.numbers;
    n['serreBrumeA'] = moves * math.sin(t * .17);
    n['serreBrumeB'] = moves * math.sin(t * .13 + 2);
    n['serreLierre'] =
        moves * (.55 * math.sin(t * .7) + .3 * math.sin(t * 1.3 + 1));
    double leaf(double pace, double phase) =>
        moves * .022 * math.sin(t * pace + phase);
    n['serreFeuilleA'] = leaf(.8, 0) + .07 * shake;
    n['serreFeuilleB'] = leaf(.95, 1.4) - .06 * shake;
    n['serreFeuilleC'] = leaf(.7, 2.6) + .08 * shake;
    n['serreLampe'] = calm ? _halo : _halo + .06 * flicker(t);
  }

  void _light(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.lamp)) {
      lampOn = !lampOn;
      if (lampOn && !calm) _bulb.surge();
      _pot.start(calm ? .2 : 1);
      frame.sounds.add(StageSound.click);
    }
    final double k = _bulb.advance(frame.dt, on: lampOn).level;
    frame.numbers['serreAmpoule'] = k;
    frame.numbers['serrePot'] =
        (calm ? .3 : 1) * .01 * math.sin(frame.t * .9) +
        .045 * _pot.advance(frame.dt);
    light = mixLight(_bulbOff, _bulbOn, k);
  }

  void _water(StageLifeFrame frame) {
    // A finger in the basin makes its own rings.
    if (frame.touches.contains(StageTouch.water)) _splash(frame);
    if (_drops.comes(frame.dt) && _dropAge < 0) _dropAge = 0;
    final Map<String, double> n = frame.numbers;
    n['serreGoutte'] = _dropAge < 0 ? 0 : 1;
    if (_dropAge >= 0) {
      _dropAge += frame.dt;
      final double y = _dropTop + _gravity * _dropAge * _dropAge / 2;
      n['serreGoutteY'] = math.min(y, _basin);
      if (y >= _basin) {
        _dropAge = -1;
        n['serreGoutte'] = 0;
        _splash(frame);
      }
    }
    _ringAge = math.min(_ringLength + _secondRing, _ringAge + frame.dt);
    double ring(double age) {
      final double k = (age / _ringLength).clamp(0, 1).toDouble();
      return age < 0 ? 1 : 1 - (1 - k) * (1 - k);
    }

    n['serreOndeA'] = ring(_ringAge);
    n['serreOndeB'] = ring(_ringAge - _secondRing);
  }

  void _splash(StageLifeFrame frame) {
    _ringAge = 0;
    frame.sounds.add(StageSound.drip);
  }

  void _butterfly(StageLifeFrame frame) {
    if (_visits.comes(frame.dt) && !calm) _visit.start();
    final double at = _visit.advance(frame.dt) * _visit.seconds;
    final Map<String, double> n = frame.numbers;
    if (!_visit.going) {
      n['serrePapillonX'] = -60;
      return;
    }
    final double out = at - _inLength - _restLength;
    final bool rests = at >= _inLength && out < 0;
    final double k = rests
        ? 1
        : out < 0
        ? soften(at / _inLength)
        : out / _outLength;
    final (double x, double y) = out < 0
        ? along((900, 520), (640, 560), (400, 330), _perch, k)
        : along(_perch, (560, 60), (380, 260), (-70, 180), k * k);
    // It never flies straight: it dances, less and less as it lands.
    final double dance = rests ? 0 : math.sin(math.pi * k);
    n['serrePapillonX'] = x + 16 * dance * math.sin(at * 5.1);
    n['serrePapillonY'] = y + 22 * dance * math.sin(at * 7.3 + 1);
    n['serrePapillonR'] = .25 * dance * math.sin(at * 3.7);
    n['serreAiles'] = rests
        ? .55 + .45 * math.cos(at * 2.4)
        : .2 + .8 * math.cos(at * 27).abs();
  }
}
