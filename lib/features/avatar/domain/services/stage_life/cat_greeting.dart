import 'face_pose.dart';
import 'life_tools.dart';

// ---- settings (seconds, unless said otherwise)
const double _turn = .3, _close = 1.5, _closing = .6;
const double _open = 2.8, _opening = .8;
const double _answer = 3.6, _pleased = 3.9, _share = 4.6, _length = 6.2;
// Where the cat is, for the head and for the eyes.
const double _headX = .37, _headY = .06, _lean = .14, _eyesX = .78, _eyesY = .2;

/// The avatar blinks slowly at the cat, as one does to say hello to it. When
/// the cat answers it tells the user, else it swallows the snub.
class CatGreeting {
  double _age = -1;
  bool _answered = true;

  bool get going => _age >= 0;

  /// The cat has to stay awake to see it.
  bool get watched => going && _age < _answer;

  void start({required bool answered}) {
    _age = 0;
    _answered = answered;
  }

  void stop() => _age = -1;

  /// Advances by [dt]; true on the frame the cat answers.
  bool step(double dt) {
    if (!going) return false;
    final double before = _age;
    _age += dt;
    if (_age >= _length) stop();
    return _answered && before < _answer && _age >= _answer;
  }

  /// The face now, or null when it is not greeting the cat.
  FacePose? get pose {
    if (!going) return null;
    if (_age >= _share) {
      return FacePose(
        brow: _answered ? .6 : -.3,
        mouth: _answered ? 0 : 1,
        stiffness: _answered ? 7 : 4,
      );
    }
    final bool turned = _age >= _turn;
    return FacePose(
      headX: turned ? _headX : _headX * .6,
      headY: turned ? _headY : 0,
      lean: turned ? _lean : 0,
      eyesX: _eyesX,
      eyesY: _eyesY,
      brow: _age < _pleased ? .15 : (_answered ? .8 : 0),
      lid:
          soften((_age - _close) / _closing) -
          soften((_age - _open) / _opening),
      stiffness: 5,
    );
  }
}
