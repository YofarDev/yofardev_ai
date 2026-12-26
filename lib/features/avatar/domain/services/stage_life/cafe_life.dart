import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
// The fog on the window: a grid of soft patches, in place px.
const int _columns = 4, _rows = 6;
const double _firstX = 307, _firstY = 206, _stepX = 70, _stepY = 68;
const double _fog = .8, _fingerWidth = 100;
const double _fogBack = 45, _wipeSpeed = 14;
// The rows a wipe without a finger clears (a screen reader's action).
const int _wipedRow = 2;
// A coffee: the machine lets off steam, the cup fills up under it, then waits
// on the counter while it cools down.
const double _pourStart = 1, _pourEnd = 4.2;
const double _served = 5.2, _cold = 45, _cleared = 50;
const double _jetLength = 1.7, _cupFade = .3;
const double _passMin = 22, _passMax = 55, _passLength = 9;
const double _breathLength = 4.4;

const PlaceLight _light = (
  lit: 0xFFF9DAB8,
  shade: 0xFF8E86AC,
  rim: 0xFFFFC884,
  rimStrength: .68,
);

/// The café on a rainy evening: rain and people behind a window that fogs up
/// and that a finger wipes, a coffee machine, a cat asleep.
///
/// Under reduced motion nobody passes in the street and the lamps hold still.
class CafeLife extends CoveringLife {
  CafeLife(int seed) : this._(math.Random(seed));

  CafeLife._(math.Random random)
    : _somebody = Now(random, _passMin, _passMax, first: 7),
      super(
        place: StagePlace.cafe,
        opacity: 'bgCafe',
        light: _light,
        touches: const <StageTouch>{StageTouch.espresso, StageTouch.window},
      );

  final Now _somebody;
  final Passing _passer = Passing(_passLength);
  final Rounds _rain = Rounds(<String, double>{'pluieA': .85, 'pluieB': .6});
  final Rounds _clouds = Rounds(<String, double>{
    'cafeNuagesA': 140,
    'cafeNuagesB': 90,
  });

  /// How clear a finger left each patch (1: just wiped), and the fog on it.
  final List<double> _clear = List<double>.filled(_columns * _rows, 0);
  final List<double> _fogs = List<double>.filled(_columns * _rows, _fog);

  /// Since the coffee was asked for; [_cleared] when there is none.
  double _coffeeAge = _cleared;
  double _cup = 0, _onCounter = 0;

  @override
  void advance(StageLifeFrame frame) {
    _rain.advance(frame, speed: calm ? .4 : 1);
    _clouds.advance(frame, speed: calm ? 0 : 1);
    _street(frame);
    _window(frame);
    _coffee(frame);
    _room(frame);
  }

  void _street(StageLifeFrame frame) {
    if (_somebody.comes(frame.dt) && !calm) _passer.start();
    final double at = _passer.advance(frame.dt);
    frame.numbers['cafePassant'] = at;
    frame.numbers['cafePassantPas'] =
        -3 * math.sin(math.pi * at * _passLength * 1.8).abs();
  }

  void _window(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.window)) {
      frame.sounds.add(StageSound.wipe);
      if (frame.rubs.isEmpty) {
        for (int column = 0; column < _columns; column++) {
          _wipe(_firstX + column * _stepX, _firstY + _wipedRow * _stepY);
        }
      }
      for (final (double x, double y) in frame.rubs) {
        _wipe(x, y);
      }
    }
    for (int i = 0; i < _fogs.length; i++) {
      _clear[i] = towards(_clear[i], 0, frame.dt / _fogBack);
      final double fog = _fog * (1 - soften(_clear[i]));
      _fogs[i] = glide(_fogs[i], fog, _wipeSpeed, frame.dt);
      frame.numbers['cafeBuee$i'] = _fogs[i];
    }
  }

  /// A finger at ([x], [y]): the patches under it go, those around thin out.
  void _wipe(double x, double y) {
    for (int i = 0; i < _clear.length; i++) {
      final double dx = _firstX + (i % _columns) * _stepX - x;
      final double dy = _firstY + (i ~/ _columns) * _stepY - y;
      final double near = 1 - math.sqrt(dx * dx + dy * dy) / _fingerWidth;
      _clear[i] = math.max(_clear[i], math.min(1, near * 1.6));
    }
  }

  void _coffee(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (frame.touches.contains(StageTouch.espresso) && _coffeeAge >= _served) {
      _coffeeAge = 0;
      frame.sounds.add(StageSound.steam);
    }
    _coffeeAge = math.min(_cleared, _coffeeAge + dt);
    final double age = _coffeeAge;
    final bool pours = age > _pourStart && age < _pourEnd;
    _cup = towards(_cup, age < _served - _cupFade ? 1 : 0, dt / _cupFade);
    _onCounter = towards(
      _onCounter,
      age >= _served && age < _cleared - 1 ? 1 : 0,
      dt / _cupFade,
    );
    final double hot = age < _served
        ? 0
        : soften((age - _served) / 1.2) * soften((_cold - age) / 8);
    final Map<String, double> n = frame.numbers;
    n['cafeTasse'] = _cup;
    n['cafePlein'] = soften((age - _pourStart - .3) / (_pourEnd - _pourStart));
    n['cafeCoule'] = pours
        ? soften(math.min(age - _pourStart, _pourEnd - age) / .2)
        : 0;
    n['cafeServie'] = _onCounter;
    n['cafeFumet'] = _onCounter * hot;
    n['cafeVapeur'] = bump(age, _jetLength);
    drawSteam(frame, calm: calm);
  }

  void _room(StageLifeFrame frame) {
    final double t = frame.t;
    final Map<String, double> n = frame.numbers;
    n['cafeChatSouffle'] = .5 - .5 * math.cos(2 * math.pi * t / _breathLength);
    n['cafeLampes'] = calm ? .6 : .6 + .03 * math.sin(t * 1.1);
    n['cafeReverbere'] = calm ? .6 : .6 + .05 * flicker(t * .6);
  }
}
