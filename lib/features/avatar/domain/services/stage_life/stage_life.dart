import '../../../../../core/models/avatar_gesture.dart';
import 'stage_life_frame.dart';

/// What the performance asks of the avatar this frame (all -1..1, but
/// [viseme] and [speaking]). It takes over from the idle life while
/// [speaking] is true or a head target holds.
class StageActing {
  const StageActing({
    this.speaking = false,
    this.held = false,
    this.yaw = 0,
    this.pitch = 0,
    this.roll = 0,
    this.gazeX = 0,
    this.gazeY = 0,
    this.brow = 0,
    this.viseme = 0,
    this.blinkSerial = 0,
  });

  /// The avatar talks (its mouth belongs to the speech).
  final bool speaking;

  /// The director holds the head somewhere (thinking, a tool, the caret).
  final bool held;

  /// To the avatar's left on screen is negative, up is positive.
  final double yaw;
  final double pitch;
  final double roll;
  final double gazeX;
  final double gazeY;
  final double brow;

  /// `Viseme.index`.
  final int viseme;

  /// Goes up by one for each blink the speech asks for.
  final int blinkSerial;
}

/// The whole stage's life: the fire, the owl, the avatar's idle life, the
/// place on screen and what the performance asks. One [step] per frame gives
/// every value to write.
class StageLife {
  StageLife({int? seed});

  /// Reduced motion: no wind in the hair, small idle head moves, a steady
  /// fire.
  bool reduceMotion = false;

  /// Advances by [dt] seconds towards [place] and returns the frame to write.
  StageLifeFrame step(
    double dt, {
    required StagePlace place,
    StageActing acting = const StageActing(),
  }) => throw UnimplementedError();

  /// The user touched [touch] (ignored outside the campfire).
  void touch(StageTouch touch) => throw UnimplementedError();

  /// The user drags on the stage: the avatar looks there (-1..1 each way,
  /// down is positive). `lookAt(0, 0)` lets go.
  void lookAt(double x, double y) => throw UnimplementedError();

  /// Plays [gesture]; [gestureDone] is true on the frame it ends.
  void play(AvatarGesture gesture) => throw UnimplementedError();

  /// True for one frame when the gesture asked for by [play] is over.
  bool get gestureDone => throw UnimplementedError();

  /// The place whose picture is fully on screen, or null while two mix.
  StagePlace? get settledPlace => throw UnimplementedError();

  /// Shows [place] at once, without a cross-fade (the first frame).
  void jumpTo(StagePlace place) => throw UnimplementedError();
}
