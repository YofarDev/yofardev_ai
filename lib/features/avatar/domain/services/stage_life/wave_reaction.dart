import 'face_pose.dart';

// ---- settings (seconds from the swell)
const double _turn = .9, _break = 1.5, _spray = 2.2, _after = 3.2;
const double _length = 4.4;

/// A big wave comes: the avatar hears it swell, says "oh" when it breaks, and
/// screws up its eyes in the spray.
class WaveReaction {
  double _age = -1;

  bool get going => _age >= 0;

  void start() => _age = 0;

  void stop() => _age = -1;

  void step(double dt) {
    if (!going) return;
    _age += dt;
    if (_age >= _length) stop();
  }

  /// The face now, or null when no big wave holds it.
  FacePose? get pose {
    if (!going) return null;
    if (_age < _turn) {
      return const FacePose(headX: .1, eyesX: .75, brow: .2, stiffness: 5);
    }
    if (_age < _break) {
      return const FacePose(
        headX: .32,
        headY: .02,
        eyesX: .8,
        eyesY: .05,
        brow: .7,
        stiffness: 7,
      );
    }
    if (_age < _spray) {
      return const FacePose(
        headX: .32,
        headY: -.12,
        eyesX: .75,
        brow: .9,
        mouth: 14,
        stiffness: 9,
      );
    }
    if (_age < _after) {
      return const FacePose(
        headX: .26,
        headY: -.06,
        eyesX: .5,
        brow: .3,
        lid: .5,
        stiffness: 6,
      );
    }
    return const FacePose(headX: .06, brow: .3, stiffness: 4);
  }
}
