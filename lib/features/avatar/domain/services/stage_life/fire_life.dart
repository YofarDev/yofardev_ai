import 'dart:math' as math;

import 'fire_frames.dart';
import 'stage_life_frame.dart';

// ---- settings
// Seconds between two spontaneous cracks.
const double _crackMin = 6, _crackMax = 15;
// Calm fire.
const double _sparksPerSecond = 4.5;
// Lean of the flame per unit of wind above the calm one.
const double _windLean = .85;
// Beyond the max lean the tip stretches out of the frame.
const double _calmWind = .26, _maxLean = .40;
const int _sparkCount = 16;
// Foot of the flame, in artboard units.
const double _footX = 656, _footY = 934;
// Stirring the embers during a flare comes back to this drawing, already high:
// the flame does not fall.
const double _restartAfter = 24, _restartAt = 10;

class _Spark {
  double x = 0, y = 0, vx = 0, vy = 0, age = 9, life = 1, phase = 0;
  bool get alive => age < life;
}

/// The fire: the flame drawing, its height and lean, the light it gives, the
/// light on the avatar, the sparks, the cracks and the stirred embers.
class FireLife implements StageLifePart {
  FireLife([int? seed]) : _random = math.Random(seed ?? 5);

  final math.Random _random;

  double _impulse = 0, _flare = 0, _sinceBurst = 9;
  int _burst = 0;

  /// Drawing of the loop, or of the flare while [_flaring].
  double _image = 0;
  bool _flaring = false;

  // Mood of the fire: calm, jump or dip, drawn at random.
  double _ardour = 1, _ardourAim = 1, _ardourChange = 1;
  double _brightness = 1, _lean = 0, _crackIn = 8;
  double _crack = 0, _softCrack = 0, _sinceSpark = 0;
  final List<_Spark> _sparks = List<_Spark>.generate(
    _sparkCount,
    (int _) => _Spark(),
  );

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  /// Smooth noise in -1..1, a different one for each [seed].
  static double _noise(double t, int seed) {
    final int i = t.floor();
    final double u = t - i, k = u * u * (3 - 2 * u);
    double hash(int n) {
      final double v =
          math.sin((n * 127.1 + seed * 311.7) % 6283.0) * 43758.5453;
      return 2 * (v - v.floorToDouble()) - 1;
    }

    return hash(i) + (hash(i + 1) - hash(i)) * k;
  }

  /// Index of the drawing to show: the loop first, then the flare.
  int get _drawing => _flaring
      ? fireLoopFrames + math.min(_image.floor(), fireFlareFrames - 1)
      : _image.floor() % fireLoopFrames;

  @override
  void advance(StageLifeFrame frame) {
    final double dt = frame.dt;
    final Map<String, double> n = frame.numbers;

    // ---- stirred embers
    _sinceBurst += dt;
    if (frame.touches.contains(StageTouch.fire) && _sinceBurst >= .9) {
      _sinceBurst = 0;
      // Quick touches keep the flare going without making it blink.
      _impulse = math.min(1, math.max(.75, _impulse + .3));
      if (!_flaring) {
        _flaring = true;
        _image = 0;
      } else if (_image >= _restartAfter) {
        _image = _restartAt;
      }
      frame.triggers.add(_burst == 0 ? 'braisesA' : 'braisesB');
      frame.sounds.add(_burst == 0 ? StageSound.embers0 : StageSound.embers1);
      frame.events.add(StageLifeEvent.fireCrack);
      _burst = 1 - _burst;
      for (int i = 0; i < 6; i++) {
        _light(lively: true);
      }
    }
    // The glow holds as long as the flame is high.
    _impulse *= math.exp(-dt * (_flaring && _image < 32 ? .3 : 1.4));
    _flare = glide(_flare, _impulse, _impulse > _flare ? 9 : 3, dt);

    // ---- spontaneous cracks
    _crackIn -= dt;
    if (_crackIn <= 0) {
      _crackIn = _between(_crackMin, _crackMax);
      _crack = 1;
      frame.events.add(StageLifeEvent.fireCrack);
      for (int i = 0; i < 5 + _random.nextInt(3); i++) {
        _light(lively: true);
      }
    }
    _crack *= math.exp(-dt * 3.2);
    _softCrack = glide(_softCrack, _crack, 8, dt);

    // ---- mood
    _ardourChange -= dt;
    if (_ardourChange <= 0) {
      final double draw = _random.nextDouble();
      _ardourAim = draw < .25
          ? _between(1.10, 1.22)
          : draw < .45
          ? _between(.72, .84)
          : _between(.92, 1.06);
      _ardourChange = draw < .25 ? _between(.8, 1.6) : _between(1.2, 3.2);
    }
    _ardour = glide(_ardour, _ardourAim, _ardourAim > _ardour ? 3 : 1.6, dt);

    // ---- flame drawing: a lively fire runs a little faster
    _image +=
        dt *
        fireFramesPerSecond *
        (_flaring
            ? 1
            : (.96 + .30 * (_ardour - 1) + .10 * _noise(frame.t * .7, 3)));
    if (_flaring && _image >= fireFlareFrames) {
      _flaring = false;
      _image += fireFlareStart + 1; // the flare joins the loop exactly there
    }
    if (!_flaring) _image %= fireLoopFrames;
    final int k = _drawing;
    n['feu_image'] = k.toDouble();

    // ---- height and lean: [width, -lean; 0, height] written as rotation,
    // scale, rotation
    final double height =
        _ardour * (1 + .035 * _noise(frame.t * 1.7, 1)) + .05 * _softCrack;
    final double push =
        (frame.wind - _calmWind) * _windLean + .07 * _noise(frame.t * .8, 20);
    _lean = glide(_lean, push / (1 + push.abs() / _maxLean), 3.5, dt);
    final double width = 1 + .25 * (_ardour - 1) + .06 * _flare;
    final double e = (width + height) / 2, f = (width - height) / 2;
    final double g = -_lean / 2, h = _lean / 2;
    final double q = math.sqrt(e * e + h * h), r = math.sqrt(f * f + g * g);
    final double a1 = math.atan2(g, f), a2 = math.atan2(h, e);
    n['feu_sx'] = q + r;
    n['feu_sy'] = q - r;
    n['feu_ra'] = (a2 + a1) / 2;
    n['feu_rb'] = (a2 - a1) / 2;

    // ---- brightness: the one of the shown drawing, smoothed, plus a shiver
    _brightness = glide(
      _brightness,
      fireFrameGlow[k].clamp(.6, 1.9).toDouble() * (.4 + .6 * _ardour),
      4 - 2 * _flare,
      dt,
    );
    final double key =
        (.93 +
                .42 * (1 - .85 * _flare) * (math.min(_brightness, 1.4) - 1) +
                .02 * _noise(frame.t * 8, 40) +
                .08 * _softCrack)
            .clamp(.68, 1.18)
            .toDouble();
    frame.glow = key + .45 * _flare;
    int lit = key < .93
        ? mixColor(0xFFFFC1A9, 0xFF98808F, (.93 - key) * 3)
        : mixColor(0xFFFFC1A9, 0xFFFFD6AE, (key - .93) * 3);
    lit = mixColor(lit, 0xFFFFDDBB, .55 * _flare);
    frame.colors['cLit'] = lit;
    frame.colors['cShade'] = 0xFF6799F9;
    frame.colors['cRim'] = 0xFFFFAE58;
    n['rimA'] = (.72 + 1.0 * (key - .93) + .2 * _flare).clamp(0, 1).toDouble();
    n['fire'] = (.62 + 1.3 * (key - .93) + .4 * _flare).clamp(0, 1).toDouble();
    n['feu_sol'] = (.60 + 1.5 * (key - .93) + .3 * _flare)
        .clamp(0, 1)
        .toDouble();

    // ---- place of the flame, for the shadows: right positive, high positive
    n['feuX'] = glide(
      n['feuX'] ?? 0,
      (fireFrameLean[k] / 26 + _lean * 2).clamp(-1, 1).toDouble(),
      9,
      dt,
    );
    n['feuY'] = glide(
      n['feuY'] ?? 0,
      ((fireFrameHeight[k] * height - 300) / 90).clamp(-1, 1).toDouble(),
      9,
      dt,
    );

    _flySparks(frame);
  }

  void _light({bool lively = false}) {
    for (final _Spark spark in _sparks) {
      if (spark.alive) continue;
      spark.x = _footX + _between(-34, 34);
      spark.y = _footY - _between(40, 130);
      spark.vx = _between(-20, 20) * (lively ? 3 : 1);
      spark.vy = lively ? _between(-330, -190) : _between(-210, -110);
      spark.life = lively ? _between(1.1, 2.2) : _between(1.4, 3.2);
      spark.age = 0;
      spark.phase = _between(0, 6.28);
      return;
    }
  }

  /// Carried by the hot air: fast in the flame, then they float, swirl and die.
  void _flySparks(StageLifeFrame frame) {
    final double dt = frame.dt;
    final Map<String, double> n = frame.numbers;
    _sinceSpark += dt * _sparksPerSecond * _ardour * (1 + 1.5 * _flare);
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
        // Swirl: the same column of air for all, seen at their height.
        final double swirl =
            95 * math.sin(spark.y * .021 + frame.t * 3.1 + spark.phase * .5) +
            60 * math.sin(spark.y * .047 - frame.t * 4.7 + spark.phase);
        spark.vx +=
            (swirl * (.35 + u) +
                (frame.wind - _calmWind) * 190 -
                spark.vx * 1.6) *
            dt;
        spark.vy += (-70 - spark.vy) * .75 * dt;
        spark.x += spark.vx * dt;
        spark.y += spark.vy * dt;
        final double twinkle =
            .78 + .22 * math.sin(spark.age * 23 + spark.phase * 3);
        opacity = math.min(1, u * 10) * (1 - u * u) * twinkle;
        n['feu_e${i}r'] = math.atan2(spark.vx, -spark.vy);
        n['feu_e${i}l'] =
            1 + math.sqrt(spark.vx * spark.vx + spark.vy * spark.vy) / 120;
      }
      n['feu_e${i}x'] = spark.x;
      n['feu_e${i}y'] = spark.y;
      n['feu_e${i}o'] = opacity.clamp(0, 1).toDouble();
    }
  }
}
