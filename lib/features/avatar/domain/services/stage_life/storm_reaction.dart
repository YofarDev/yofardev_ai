import 'dart:math' as math;

/// How much of itself the avatar gives to a strike.
enum StormSize {
  /// Up at the flash, braced, the start at the clap, a look at the user.
  whole,

  /// A glance up and eyelids that tighten at the clap.
  glance,

  /// A blink at the clap.
  blink,
}

/// Where a reaction holds the face. The head and the eyes are -1..1 (x to the
/// right, y down), [lid] goes from 0 (open) to 1 (closed), [mouth] is a viseme.
typedef StormPose = ({
  double headX,
  double headY,
  double eyesX,
  double eyesY,
  double brow,
  double lid,
  int mouth,
  double stiffness,
});

// ---- settings (seconds, unless said otherwise)
// He notices the flash a little late.
const double _notice = .12;
const double _braceBefore = .25, _shut = .5, _relief = 1.3, _length = 2.1;
// A clap this soon after the flash is close: it always gets the whole reaction.
const double _close = 1;
// The strikes add up and are forgotten by half in this time.
const double _forget = 45, _tired = .75, _used = 1.75;
// The mouths: at rest, lips pressed, and a small "oh" when it is close.
const int _smile = 0, _pressed = 1, _oh = 14;
const double _gasp = .2, _wince = .22;
// How much of the head's way a glance goes.
const double _glanceHead = .45;

/// What a lightning strike does to an avatar that nobody speaks to: it hears
/// the clap coming, since the wait is known at the flash. A strike soon after
/// another gets less.
class StormReaction {
  double _heat = 0, _age = -1, _clapAt = 0;
  StormSize _size = StormSize.blink;

  bool get going => _age >= 0;
  StormSize get size => _size;

  /// The breath is held between the flash and the clap.
  bool get holdsBreath =>
      going && _size == StormSize.whole && _age > _notice && _age < _clapAt;

  /// Lightning, and its thunder [wait] seconds later.
  void strike(double wait) {
    _size = wait < _close || _heat < _tired
        ? StormSize.whole
        : _heat < _used
        ? StormSize.glance
        : StormSize.blink;
    _heat += 1;
    _age = 0;
    _clapAt = wait;
  }

  void stop() => _age = -1;

  /// Advances by [dt]; true on the frame of the clap.
  bool step(double dt) {
    _heat *= math.pow(.5, dt / _forget);
    if (!going) return false;
    final double before = _age;
    _age += dt;
    final double end = switch (_size) {
      StormSize.whole => _length,
      StormSize.glance => _shut,
      StormSize.blink => .1,
    };
    if (_age >= _clapAt + end) {
      stop();
      return false;
    }
    return before < _clapAt && _age >= _clapAt;
  }

  /// The face now, or null when the reaction leaves it alone.
  StormPose? get pose {
    if (!going || _age < _notice) return null;
    final double after = _age - _clapAt;
    return switch (_size) {
      StormSize.blink => null,
      StormSize.glance => (
        headX: -.15 * _glanceHead,
        headY: -.26 * _glanceHead,
        eyesX: -.35,
        eyesY: -.75,
        brow: after < 0 ? .3 : -.5,
        lid: after < 0 || after > _wince ? 0 : 1,
        mouth: after < 0 ? _smile : _pressed,
        stiffness: 7,
      ),
      StormSize.whole => _whole(after),
    };
  }

  StormPose _whole(double after) {
    if (after < -_braceBefore) {
      return (
        headX: -.15,
        headY: -.26,
        eyesX: -.35,
        eyesY: -.75,
        brow: .6,
        lid: 0,
        mouth: _smile,
        stiffness: 9,
      );
    }
    if (after < 0) {
      return (
        headX: -.05,
        headY: .12,
        eyesX: 0,
        eyesY: -.3,
        brow: -.35,
        lid: .45,
        mouth: _pressed,
        stiffness: 9,
      );
    }
    if (after < _shut) {
      return (
        headX: 0,
        headY: .28,
        eyesX: 0,
        eyesY: -.3,
        brow: -.9,
        lid: 1,
        mouth: _clapAt < _close && after < _gasp ? _oh : _pressed,
        stiffness: 15,
      );
    }
    if (after < _relief) {
      return (
        headX: -.08,
        headY: -.15,
        eyesX: -.3,
        eyesY: -.7,
        brow: .35,
        lid: 0,
        mouth: _smile,
        stiffness: 7,
      );
    }
    return (
      headX: 0,
      headY: 0,
      eyesX: 0,
      eyesY: 0,
      brow: .4,
      lid: 0,
      mouth: _smile,
      stiffness: 6,
    );
  }
}
