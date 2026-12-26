import 'dart:math' as math;

import 'covering_life.dart';
import 'hearth_frames.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
// The fire cracks by itself.
const double _crackMin = 7, _crackMax = 17;
const double _sparksPerSecond = 2.6;
const int _sparkCount = 12;
// Foot of the flame, in the place's px, and where the chimney swallows sparks.
const double _footX = 796, _footY = 838, _flue = 640;
// Stirring the embers during a flare comes back to this drawing, already high.
const double _restartAfter = 16, _restartAt = 7, _flareHolds = 17;
// The kettle: how far it swings (radians), and when it boils over by itself.
const double _swing = .026, _boilMin = 22, _boilMax = 48;
// A gust of snow outside: its draught reaches the fire and the lantern later.
const double _gustMin = 20, _gustMax = 45, _gustLength = 3.6, _draught = .16;
const double _lantern = .88;

const PlaceLight _firelight = (
  lit: 0xFFFFC1A6,
  shade: 0xFF6B9FF8,
  rim: 0xFFFFB060,
  rimStrength: .76,
);

class _Spark {
  double x = _footX, y = _footY, vx = 0, vy = 0, age = 9, life = 1, phase = 0;
  bool get alive => age < life;
}

/// The mountain hut: a fire in the hearth with its kettle, an oil lantern, and
/// the snow outside that a gust sometimes throws against the window.
///
/// Under reduced motion the light is steady and no gust comes by itself.
class HutLife extends CoveringLife {
  HutLife(int seed) : this._(math.Random(seed));

  HutLife._(this._random)
    : _cracks = Now(_random, _crackMin, _crackMax, first: 4),
      _boils = Now(_random, _boilMin, _boilMax, first: 9),
      _gusts = Now(_random, _gustMin, _gustMax, first: 6),
      super(
        place: StagePlace.mountainHut,
        opacity: 'bgRefuge',
        light: _firelight,
        touches: const <StageTouch>{
          StageTouch.fire,
          StageTouch.kettle,
          StageTouch.gust,
        },
      );

  final math.Random _random;
  final Now _cracks, _boils, _gusts;
  final Passing _gust = Passing(_gustLength);
  final Shake _kettle = Shake(perSecond: .95, fade: .75);
  final List<_Spark> _sparks = List<_Spark>.generate(
    _sparkCount,
    (int _) => _Spark(),
  );

  /// Drawing of the loop, or of the flare while [_flaring].
  double _image = 0;
  bool _flaring = false;
  double _impulse = 0, _flare = 0, _sinceStirred = 9;
  int _burst = 0;

  // Mood of the fire, drawn at random.
  double _ardour = 1, _ardourAim = 1, _ardourChange = 1;
  double _brightness = 1, _crack = 0, _sinceSpark = 0;

  double _steam = 0, _steamAim = 0;
  double _shutter = _lantern;

  /// Where the light of the fire is, for the avatar's shadows (null: just
  /// arrived, the place before says it).
  double? _lightX, _lightY;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  int get _drawing => _flaring
      ? hearthLoopFrames + math.min(_image.floor(), hearthFlareFrames - 1)
      : _image.floor() % hearthLoopFrames;

  @override
  void arrive() {
    _lightX = null;
    _lightY = null;
  }

  @override
  void advance(StageLifeFrame frame) {
    final double draught = _wind(frame);
    _stir(frame);
    _burn(frame, draught);
    _boil(frame);
    _flySparks(frame, draught);
  }

  /// The gust at the window and the lantern it shakes; how strong the draught
  /// is in the room, 0..1.
  double _wind(StageLifeFrame frame) {
    final bool touched = frame.touches.contains(StageTouch.gust);
    if (touched && !_gust.going) frame.sounds.add(StageSound.gust);
    if (_gusts.comes(frame.dt) && !calm || touched) _gust.start();
    final double k = _gust.advance(frame.dt);
    final Map<String, double> n = frame.numbers;
    n['foyer_rafale'] = calm ? 0 : k;
    n['foyer_voile'] = (calm ? .4 : .8) * math.sin(math.pi * k);
    final double draught = calm ? 0 : bump(k - _draught, 1 - _draught);
    // The lantern's flame ducks under the draught, and trembles.
    final double aim =
        _lantern +
        (calm ? 0 : .05 * flicker(frame.t)) -
        draught * (.34 + .16 * wander(frame.t * 9, 7));
    _shutter = glide(_shutter, aim, 14, frame.dt);
    n['foyer_lanterne'] = _shutter.clamp(0, 1).toDouble();
    return draught;
  }

  /// The embers a finger stirs, and the cracks that come by themselves.
  void _stir(StageLifeFrame frame) {
    final double dt = frame.dt;
    _sinceStirred += dt;
    if (frame.touches.contains(StageTouch.fire) && _sinceStirred >= .9) {
      _sinceStirred = 0;
      _impulse = math.min(1, math.max(.75, _impulse + .3));
      if (!_flaring) {
        _flaring = true;
        _image = 0;
      } else if (_image >= _restartAfter) {
        _image = _restartAt;
      }
      frame.sounds.add(_burst == 0 ? StageSound.embers0 : StageSound.embers1);
      frame.events.add(StageLifeEvent.fireCrack);
      _burst = 1 - _burst;
      for (int i = 0; i < 7; i++) {
        _light(lively: true);
      }
    }
    // The glow holds as long as the flame is high.
    _impulse *= math.exp(-dt * (_flaring && _image < _flareHolds ? .35 : 1.6));
    _flare = glide(_flare, _impulse, _impulse > _flare ? 9 : 3, dt);

    if (_cracks.comes(dt)) {
      _crack = 1;
      frame.events.add(StageLifeEvent.fireCrack);
      for (int i = 0; i < 3 + _random.nextInt(3); i++) {
        _light(lively: true);
      }
    }
    _crack *= math.exp(-dt * 3.2);
  }

  void _burn(StageLifeFrame frame, double draught) {
    final double dt = frame.dt, t = frame.t;
    final Map<String, double> n = frame.numbers;
    _ardourChange -= dt;
    if (_ardourChange <= 0) {
      final double draw = _random.nextDouble();
      _ardourAim = draw < .25
          ? _between(1.08, 1.18)
          : draw < .45
          ? _between(.78, .88)
          : _between(.93, 1.05);
      _ardourChange = _between(1.2, 3.2);
    }
    _ardour = glide(_ardour, _ardourAim, _ardourAim > _ardour ? 3 : 1.6, dt);

    // The chimney draws when the wind blows over the roof: a quicker flame.
    _image +=
        dt *
        hearthFramesPerSecond *
        (_flaring ? 1 : .98 + .3 * (_ardour - 1) + .28 * draught);
    if (_flaring && _image >= hearthFlareFrames) {
      _flaring = false;
      _image += 1; // the flare joins the loop exactly there
    }
    if (!_flaring) _image %= hearthLoopFrames;
    final int k = _drawing;
    n['foyer_image'] = k.toDouble();
    n['foyer_s'] =
        _ardour * (1 + .03 * wander(t * 1.7, 1)) +
        .05 * _crack +
        (_flaring ? .04 : .2) * draught;
    final double lean =
        .035 * wander(t * .8, 20) + .05 * draught * wander(t * 3, 5);
    n['foyer_p'] = lean;

    // ---- brightness: the one of the shown drawing, smoothed, plus a shiver
    final double drawn =
        hearthFrameGlow[k].clamp(.6, 1.9).toDouble() * (.4 + .6 * _ardour);
    _brightness = calm
        ? glide(_brightness, 1, 1.5, dt)
        : glide(_brightness, drawn, 4 - 2 * _flare, dt);
    final double shiver = calm
        ? 0
        : .02 * wander(t * 8, 40) + .08 * _crack + .05 * draught;
    final double flare = (calm ? .4 : 1) * _flare;
    final double key =
        (.93 +
                .42 * (1 - .85 * flare) * (math.min(_brightness, 1.4) - 1) +
                shiver)
            .clamp(.68, 1.18)
            .toDouble();
    frame.glow = key + .45 * flare;
    n['foyer_feu'] = (.62 + 1.3 * (key - .93) + .36 * flare)
        .clamp(0, 1)
        .toDouble();
    final int warm = key < .93
        ? mixColor(_firelight.lit, 0xFF98808F, (.93 - key) * 3)
        : mixColor(_firelight.lit, 0xFFFFD6AE, (key - .93) * 3);
    light = (
      lit: mixColor(warm, 0xFFFFDDBB, .5 * flare),
      shade: _firelight.shade,
      rim: _firelight.rim,
      rimStrength: (_firelight.rimStrength + key - .93 + .2 * flare)
          .clamp(0, 1)
          .toDouble(),
    );

    // ---- where that light is, for the avatar's shadows
    double follow(double? from, double other, double to) =>
        glide(from ?? other, to.clamp(-1, 1).toDouble(), calm ? 1.5 : 9, dt);
    _lightX = follow(
      _lightX,
      n['feuX'] ?? 0,
      calm ? 0 : hearthFrameLean[k] / 16 + lean * 6,
    );
    _lightY = follow(
      _lightY,
      n['feuY'] ?? 0,
      calm ? 0 : (hearthFrameGlow[k] * _ardour - 1) * 1.6,
    );
    n['feuX'] = _lightX!;
    n['feuY'] = _lightY!;
  }

  /// The kettle swings under a finger, and boils over now and then.
  void _boil(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.kettle)) {
      _kettle.start(calm ? .15 : 1);
      _steamAim = 1;
      frame.sounds.add(StageSound.steam);
    }
    if (_boils.comes(frame.dt)) {
      _steamAim = math.max(_steamAim, .75);
      if (!calm) _kettle.start(.22);
    }
    _steamAim *= math.exp(-frame.dt * .55);
    _steam = glide(_steam, _steamAim, 5, frame.dt);
    final Map<String, double> n = frame.numbers;
    n['foyer_vapeur'] = _steam;
    drawSteam(frame, calm: calm);
    n['foyer_bouilloire'] =
        _swing * _kettle.advance(frame.dt) +
        (calm ? 0 : .0025 * math.sin(frame.t * 1.1));
  }

  void _light({bool lively = false}) {
    for (final _Spark spark in _sparks) {
      if (spark.alive) continue;
      spark
        ..x = _footX + _between(-34, 30)
        ..y = _footY - _between(10, 60)
        ..vx = _between(-14, 14) * (lively ? 2.2 : 1)
        ..vy = lively ? _between(-210, -130) : _between(-120, -70)
        ..life = lively ? _between(.9, 1.7) : _between(1.2, 2.4)
        ..age = 0
        ..phase = _between(0, 6.28);
      return;
    }
  }

  /// They rise in the hot air, swirl and go up the chimney.
  void _flySparks(StageLifeFrame frame, double draught) {
    final double dt = frame.dt;
    final Map<String, double> n = frame.numbers;
    _sinceSpark +=
        dt * _sparksPerSecond * (calm ? .3 : _ardour + 2 * _flare + draught);
    if (_sinceSpark >= 1) {
      _sinceSpark -= _between(.4, 1.6);
      _light();
    }
    for (int i = 0; i < _sparkCount; i++) {
      final _Spark spark = _sparks[i];
      spark.age += dt;
      double opacity = 0;
      if (spark.alive) {
        final double u = spark.age / spark.life;
        final double swirl =
            60 * math.sin(spark.y * .031 + frame.t * 3.1 + spark.phase * .5) +
            38 * math.sin(spark.y * .067 - frame.t * 4.7 + spark.phase);
        // The flue pulls them towards the middle.
        spark.vx +=
            (swirl * (.35 + u) + (_footX - spark.x) * 1.4 - spark.vx * 1.6) *
            dt;
        spark.vy += (-90 - 60 * draught - spark.vy) * .8 * dt;
        spark.x += spark.vx * dt;
        spark.y += spark.vy * dt;
        final double twinkle =
            .78 + .22 * math.sin(spark.age * 23 + spark.phase * 3);
        opacity =
            math.min(1, u * 10) *
            (1 - u * u) *
            twinkle *
            ((spark.y - _flue) / 50).clamp(0, 1);
      }
      n['foyer_e${i}x'] = spark.x;
      n['foyer_e${i}y'] = spark.y;
      n['foyer_e${i}o'] = opacity.clamp(0, 1).toDouble();
    }
  }
}
