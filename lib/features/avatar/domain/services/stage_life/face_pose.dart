/// Where a reaction holds the face for a moment. The head and the eyes are
/// -1..1 (x to the right, y down).
class FacePose {
  const FacePose({
    this.headX = 0,
    this.headY = 0,
    this.lean = 0,
    this.eyesX = 0,
    this.eyesY = 0,
    this.brow = 0,
    this.lid = 0,
    this.mouth = 0,
    this.browTilt = 0,
    this.bend = 0,
    required this.stiffness,
  });

  final double headX, headY;

  /// How far the head leans, on top of what its turn gives.
  final double lean;
  final double eyesX, eyesY;
  final double brow;

  /// The eyelids, 0 (open) to 1 (closed).
  final double lid;

  /// A viseme.
  final int mouth;

  /// The inner ends of the brows: 1 up (sorry), -1 down (cross).
  final double browTilt;

  /// The corners of the mouth: 1 up, -1 down.
  final double bend;

  /// How fast the head goes there.
  final double stiffness;
}
