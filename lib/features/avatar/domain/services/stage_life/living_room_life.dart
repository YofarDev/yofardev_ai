import 'dart:math' as math;

import 'covering_life.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
const double _switchOff = .3, _switchOn = .09;
// The glow around the lamp: its strength, how much it breathes, and what the
// moment it comes on adds.
const double _halo = .30, _haloBreath = .025, _surge = .55;
const double _strokeLength = 3.6;
// Between two beats of the tail's tip, twitches of an ear, naps, and changes
// of a window in the city.
const double _beatMin = 3, _beatMax = 8;
const double _earMin = 4, _earMax = 11;
const double _napMin = 4, _napMax = 9;
// The cat answers a greeting: its eyes close that long, and an ear twitches.
const double _answerLength = 1;
const double _cityMin = 6, _cityMax = 16;
const int _windowCount = 6;

const PlaceLight _lampOn = (
  lit: 0xFFF8DCCA,
  shade: 0xFF8496C0,
  rim: 0xFFFFB468,
  rimStrength: .72,
);
// Cold, with little contrast.
const PlaceLight _lampOff = (
  lit: 0xFF8290C8,
  shade: 0xFFBCC2E0,
  rim: 0xFF5C88D8,
  rimStrength: .3,
);

/// The living room at night: the lamp, the cat, the windows of the city, and
/// the light the lamp throws on the avatar.
///
/// Under reduced motion no surge of light, and the cat only breathes and closes
/// its eyes.
class LivingRoomLife extends CoveringLife implements LampLife {
  LivingRoomLife([int? seed])
    : _random = math.Random(seed),
      super(
        place: StagePlace.livingRoom,
        opacity: 'bgSalon',
        light: _lampOn,
        // The lamp stands on the other side of the avatar than the fire.
        leftLight: 1,
        touches: const <StageTouch>{StageTouch.lamp, StageTouch.cat},
      ) {
    _beatIn = _between(1.5, 4);
    _earIn = _between(2, 6);
    _napIn = _between(2, 5);
    _cityIn = _between(3, 8);
  }

  final math.Random _random;

  @override
  bool lampOn = true;

  // ---- the lamp
  double _lamp = 1, _flash = 0;

  // ---- the cat
  double _breath = 0, _period = 4.2;

  /// What is left of the answer to a stroke.
  double _stroke = 0;
  double _head = 0, _eyes = 0, _wave = 0, _wavePhase = 0;
  double _beatIn = 0, _beatAge = 9;
  double _earIn = 0, _earAge = 9;
  bool _earTwice = false;
  double _napIn = 0, _nap = 0, _answering = 0;

  // ---- the city
  double _cityIn = 0;
  final List<double> _windows = List<double>.filled(_windowCount, 0);
  final List<double> _windowAims = List<double>.filled(_windowCount, 0);

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  static double _towards(double from, double to, double step) =>
      to > from ? math.min(to, from + step) : math.max(to, from - step);

  @override
  void advance(StageLifeFrame frame) {
    _shine(frame);
    _cat(frame);
    _city(frame);
  }

  void _shine(StageLifeFrame frame) {
    final double dt = frame.dt;
    if (frame.touches.contains(StageTouch.lamp)) {
      lampOn = !lampOn;
      _flash = lampOn && !calm ? 1 : 0;
      frame.sounds.add(StageSound.lamp);
    }
    _lamp = _towards(
      _lamp,
      lampOn ? 1 : 0,
      dt / (lampOn ? _switchOn : _switchOff),
    );
    _flash *= math.exp(-dt * 6);
    final double k = _lamp * _lamp * (3 - 2 * _lamp);
    final double flash = _flash * k;
    final double breath = calm
        ? 0
        : _haloBreath *
              (.7 * math.sin(frame.t * 1.25) +
                  .3 * math.sin(frame.t * 2.9 + 1));
    frame.numbers['salonLampe'] = k;
    frame.numbers['salonHalo'] = (k * (_halo + breath) + _surge * flash)
        .clamp(0, 1)
        .toDouble();

    final PlaceLight now = mixLight(_lampOff, _lampOn, k);
    light = (
      lit: mixColor(now.lit, 0xFFFFF0D8, .7 * flash),
      shade: now.shade,
      rim: now.rim,
      rimStrength: (now.rimStrength + .28 * flash).clamp(0, 1).toDouble(),
    );
  }

  void _cat(StageLifeFrame frame) {
    final double dt = frame.dt;
    final Map<String, double> n = frame.numbers;
    if (frame.touches.contains(StageTouch.cat)) {
      if (_stroke <= 0) frame.sounds.add(StageSound.purr);
      _stroke = _strokeLength;
    }
    final bool happy = _stroke > 0;
    _stroke -= dt;

    // Slow breath, deeper and faster under the hand.
    _period = glide(_period, happy ? 2.6 : 4.2, 1.5, dt);
    _breath += dt / _period;
    n['salonChatSouffle'] = .5 - .5 * math.cos(2 * math.pi * _breath);

    // The head comes up fast and goes down gently.
    final bool lifted = happy && _stroke > .5 && !calm;
    _head = glide(_head, lifted ? 1 : 0, lifted ? 13 : 3, dt);
    n['salonChatTete'] = _head;

    // Drowsy eyes (drawn half closed), shut with pleasure under the hand.
    _napIn -= dt;
    if (_napIn <= 0) {
      _nap = _between(.8, 2.8);
      _napIn = _nap + _between(_napMin, _napMax);
    }
    _nap -= dt;
    if (frame.catWatched) {
      _nap = 0;
      _napIn = math.max(_napIn, 1);
    }
    _answering -= dt;
    if (frame.catAnswers) {
      frame.catAnswers = false;
      _answering = _answerLength;
      _napIn = math.max(_napIn, 2 * _answerLength);
      _earIn = 0;
    }
    final bool closed = (happy && _stroke > .4) || _nap > 0 || _answering > 0;
    _eyes = glide(_eyes, closed ? 1 : 0, happy ? 18 : (closed ? 4 : 7), dt);
    n['salonChatYeux'] = _eyes;
    n['salonChatClos'] = ((_eyes - .7) / .25).clamp(0, 1).toDouble();

    _ear(n, dt);
    _tail(n, dt, happy);
  }

  /// A twitch, sometimes two.
  void _ear(Map<String, double> n, double dt) {
    _earIn -= dt;
    if (_earIn <= 0) {
      _earIn = _between(_earMin, _earMax);
      _earAge = 0;
      _earTwice = _random.nextDouble() < .35;
    }
    _earAge += dt;
    double twitch(double t) =>
        t > 0 && t < .18 ? math.sin(math.pi * t / .18) : 0;
    n['salonChatOreille'] = calm
        ? 0
        : twitch(_earAge) + (_earTwice ? twitch(_earAge - .24) : 0);
  }

  /// The tip beats now and then; under the hand a wave runs along the tail.
  void _tail(Map<String, double> n, double dt, bool happy) {
    _beatIn -= dt;
    if (_beatIn <= 0) {
      _beatIn = _between(_beatMin, _beatMax);
      _beatAge = 0;
    }
    _beatAge += dt;
    final double beat = _beatAge < 1.3 && !calm
        ? math.sin(math.pi * _beatAge / 1.3) *
              math.sin(2 * math.pi * _beatAge * 1.6).abs()
        : 0;
    final bool waving = happy && _stroke > .6 && !calm;
    _wave = glide(_wave, waving ? 1 : 0, waving ? 9 : 2.5, dt);
    _wavePhase += dt * 2 * math.pi * 1.15;
    double sway(int i) =>
        _wave * (.25 + .2 * i) * math.sin(_wavePhase - i * 1.3);
    n['salonQueue0'] = .25 * sway(0);
    n['salonQueue1'] = .25 * beat + sway(1) + .2 * _wave;
    n['salonQueue2'] = .75 * beat + sway(2) + .25 * _wave;
  }

  /// Now and then someone in the city turns a light on or off.
  void _city(StageLifeFrame frame) {
    _cityIn -= frame.dt;
    if (_cityIn <= 0) {
      _cityIn = _between(_cityMin, _cityMax);
      final int i = _random.nextInt(_windowCount);
      _windowAims[i] = 1 - _windowAims[i];
    }
    for (int i = 0; i < _windowCount; i++) {
      _windows[i] = _towards(_windows[i], _windowAims[i], frame.dt / .18);
      frame.numbers['salonFen$i'] = _windows[i];
    }
  }
}
