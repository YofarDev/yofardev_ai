import 'dart:math' as math;

import 'life_tools.dart';
import 'stage_life_frame.dart';

/// The light of a place on the avatar: lit side, shaded side, rim, and the
/// rim's strength.
typedef PlaceLight = ({int lit, int shade, int rim, double rimStrength});

/// Mixes two lights.
PlaceLight mixLight(PlaceLight a, PlaceLight b, double k) => (
  lit: mixColor(a.lit, b.lit, k),
  shade: mixColor(a.shade, b.shade, k),
  rim: mixColor(a.rim, b.rim, k),
  rimStrength:
      a.rimStrength +
      (b.rimStrength - a.rimStrength) * k.clamp(0, 1).toDouble(),
);

/// The life of a place drawn over everything else.
///
/// It gives its [light] instead of writing it in the frame: the place on screen
/// decides which light the avatar gets.
abstract class CoveringLife implements StageLifePart {
  CoveringLife({
    required this.place,
    required this.opacity,
    required this.light,
    this.leftLight = 0,
    this.touches = const <StageTouch>{},
  });

  final StagePlace place;

  /// The view model number that shows the place, 0..1.
  final String opacity;

  /// 1 when the light on the avatar comes from the left of the screen.
  final double leftLight;

  /// What can be touched here.
  final Set<StageTouch> touches;

  PlaceLight light;

  /// Reduced motion.
  bool calm = false;

  int get lit => light.lit;
  int get shade => light.shade;
  int get rim => light.rim;
  double get rimStrength => light.rimStrength;

  /// The avatar comes in.
  void arrive() {}
}

/// A place with a lamp the user can light and put out.
abstract interface class LampLife {
  /// Whether it is lit (or on its way there).
  abstract bool lampOn;
}

/// A lamp's light: it comes on at once with a short surge, and goes out softly.
class LampLight {
  static const double _switchOff = .3, _switchOn = .09;

  double _level = 1, _surging = 0;

  /// Just lit: a surge of light.
  void surge() => _surging = 1;

  /// How much it lights, 0..1, and what the surge adds (0..1).
  ({double level, double surge}) advance(double dt, {required bool on}) {
    _level = towards(_level, on ? 1 : 0, dt / (on ? _switchOn : _switchOff));
    _surging *= math.exp(-dt * 6);
    final double level = soften(_level);
    return (level: level, surge: _surging * level);
  }
}
