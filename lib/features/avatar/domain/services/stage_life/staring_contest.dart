import 'face_pose.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds from the start)
const double _hard = 2.4, _burns = 3.9;
// He wins: the gull leaves, he watches it go, then tells the user.
const double _yields = 5, _share = 7.4, _wonLength = 9.4;
// He loses: he blinks, and looks away as if nothing had happened.
const double _blinks = 4.4, _shut = .5, _away = 5.1, _lostLength = 7.8;

/// The avatar stares at the gull on its post until one of them gives up.
class StaringContest {
  double _age = -1;
  bool _wins = true;

  bool get going => _age >= 0;

  /// Nobody may blink.
  bool get staring => going && _age < (_wins ? _yields : _blinks);

  void start({required bool wins}) {
    _age = 0;
    _wins = wins;
  }

  void stop() => _age = -1;

  /// Advances by [dt] and says what the gull does.
  GullCue step(double dt) {
    if (!going) return GullCue.none;
    final double before = _age;
    _age += dt;
    final double end = _wins ? _yields : _away;
    if (before < end && _age >= end) {
      return _wins ? GullCue.yields : GullCue.wins;
    }
    if (_age >= (_wins ? _wonLength : _lostLength)) stop();
    return going && _age < end ? GullCue.held : GullCue.none;
  }

  /// The face now, or null outside of a contest.
  FacePose? get pose {
    if (!going) return null;
    if (staring) return _stare;
    return _wins ? _won : _lost;
  }

  FacePose get _stare => FacePose(
    headX: .36,
    headY: .1,
    lean: -.08,
    eyesX: .8,
    eyesY: .25,
    brow: -.5 - .2 * soften(_age - _hard) - .2 * soften(_age - _burns),
    lid: .25 + .1 * soften(_age - _hard) + .1 * soften(_age - _burns),
    mouth: 1,
    stiffness: 4.6,
  );

  FacePose get _won => _age < _share
      ? const FacePose(headX: .3, eyesX: .6, eyesY: .1, brow: .9, stiffness: 5)
      : const FacePose(brow: .6, stiffness: 5);

  FacePose get _lost => _age < _away
      ? FacePose(
          headX: .34,
          headY: .1,
          eyesX: .7,
          eyesY: .25,
          lid: _age < _blinks + _shut ? 1 : 0,
          stiffness: 5,
        )
      : const FacePose(
          headX: -.3,
          headY: -.08,
          eyesX: -.6,
          eyesY: -.15,
          brow: .3,
          mouth: 14, // it whistles
          stiffness: 5,
        );
}
