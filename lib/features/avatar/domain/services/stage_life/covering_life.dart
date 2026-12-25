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
