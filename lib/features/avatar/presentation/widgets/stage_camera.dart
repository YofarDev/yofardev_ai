import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/models/performance/shot.dart';
import '../../domain/services/glide.dart';
import '../rive/stage_framing.dart';

/// The Rive textures' scale while the camera frames its current shot, published
/// by [StageCamera].
///
/// The Rive views pass it to `RenderResolution.layout(scale:)`. It changes
/// at most twice per camera command (growing at its start, shrinking at its
/// end), never per frame of a move, so reading it does not rebuild them while
/// the camera glides.
class StageRenderScale extends InheritedWidget {
  const StageRenderScale({
    super.key,
    required this.scale,
    required super.child,
  });

  final double scale;

  /// The scale above [context]; 1 when there is no [StageCamera].
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StageRenderScale>()?.scale ??
      1;

  @override
  bool updateShouldNotify(StageRenderScale oldWidget) =>
      scale != oldWidget.scale;
}

/// What a [StageCamera] frames right now, for the chrome drawn over the
/// stage outside the camera (the speech bubble maps the
/// mouth to the screen through it).
///
/// [frame] is computed when read, so it is exact for the frame being
/// built; it notifies whenever the camera moves (a command, each frame of a
/// glide or a creep, a new stage size), never from inside a build. Without
/// a camera attached it is the identity on no stage.
class StageCameraView extends ChangeNotifier {
  _StageCameraState? _camera;
  bool _disposed = false;

  /// The stage box the camera frames (null before its first layout).
  Size? get size => _camera?._size;

  /// The framing on screen now (`p' = zoom * p + translate`).
  StageFrame get frame {
    final _StageCameraState? camera = _camera;
    final Size? size = camera?._size;
    if (camera == null || size == null) {
      return StageFraming.identity;
    }
    return camera._framingAt(size);
  }

  /// The framing the camera comes to rest on once its running moves end
  /// ([frame] when it is still).
  StageFrame get arrival {
    final _StageCameraState? camera = _camera;
    final Size? size = camera?._size;
    if (camera == null || size == null) {
      return StageFraming.identity;
    }
    return StageFraming.of(
      camera._command.shot,
      size,
      creep: camera._command.creep,
    );
  }

  /// The shot the camera was last told to frame.
  Shot get shot => _camera?._command.shot ?? Shot.wide;

  // Attach and detach happen while the tree builds or unmounts: listeners
  // may rebuild, so they hear it once the frame is over.
  void _attach(_StageCameraState camera) {
    _camera = camera;
    _movedAfterFrame();
  }

  void _detach(_StageCameraState camera) {
    if (_camera == camera) {
      _camera = null;
      _movedAfterFrame();
    }
  }

  void _moved() {
    // A shot set while the tree builds (reduce motion switched on: the
    // stage tells the camera director from didChangeDependencies) reaches
    // the listeners once the frame is over: one of them (the speech bubble)
    // is not below the camera and may rebuild.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _movedAfterFrame();
      return;
    }
    notifyListeners();
  }

  void _movedAfterFrame() {
    SchedulerBinding.instance.addPostFrameCallback((Duration _) {
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The camera over the stage: transforms [child] (the Rive scene, the avatar
/// and their layers, all locked together) to frame the director's
/// [CameraShot]s. Rive-free; the geometry is [StageFraming].
///
/// A command is applied when [shot] changes: a cut jumps, an ease glides to
/// the shot's framing over [CameraShot.duration], a [Glide]: it leaves at the
/// speed the camera already has, so an ease that takes over from another one
/// shows no jolt. The shot's creep is a second, slower glide on top; a
/// command on the shot already framed only moves the creep and lets a running
/// ease finish. A ticker runs only while something moves; at rest the camera
/// costs nothing. A change of the stage's size reframes at once.
class StageCamera extends StatefulWidget {
  const StageCamera({
    super.key,
    required this.shot,
    required this.child,
    this.view,
  });

  final ValueListenable<CameraShot> shot;
  final Widget child;

  /// Published with what the camera frames, for the chrome (null: none).
  final StageCameraView? view;

  @override
  State<StageCamera> createState() => _StageCameraState();
}

typedef _Framing = StageFrame;

class _StageCameraState extends State<StageCamera>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);

  /// Bumped to repaint the transform; the child is never rebuilt.
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);

  late CameraShot _command;
  Size? _size;

  /// What is left of the way to the command's framing (null: no ease runs):
  /// added to the framing, each part glides to 0.
  ({Glide zoom, Glide x, Glide y})? _ease;

  /// The creep's own glide (null: it rests on the command's creep).
  Glide? _creep;

  /// The ticker's time, and when [_ease] and [_creep] started on it.
  Duration _now = Duration.zero;
  Duration _easeStart = Duration.zero;
  Duration _creepStart = Duration.zero;

  /// The textures' scale on screen.
  double _renderScale = 1;

  @override
  void initState() {
    super.initState();
    _command = widget.shot.value;
    widget.shot.addListener(_onShot);
    widget.view?._attach(this);
  }

  @override
  void didUpdateWidget(StageCamera oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shot != oldWidget.shot) {
      oldWidget.shot.removeListener(_onShot);
      widget.shot.addListener(_onShot);
      _onShot();
    }
    if (widget.view != oldWidget.view) {
      oldWidget.view?._detach(this);
      widget.view?._attach(this);
    }
  }

  @override
  void dispose() {
    widget.shot.removeListener(_onShot);
    widget.view?._detach(this);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  static double _seconds(Duration d) =>
      d.inMicroseconds / Duration.microsecondsPerSecond;

  /// The framing [ahead] seconds after the frame on screen.
  _Framing _framingAt(Size size, {double ahead = 0}) {
    final double creep =
        _creep?.at(_seconds(_now - _creepStart) + ahead) ?? _command.creep;
    final _Framing target = StageFraming.of(_command.shot, size, creep: creep);
    final ({Glide zoom, Glide x, Glide y})? ease = _ease;
    if (ease == null) {
      return target;
    }
    final double t = _seconds(_now - _easeStart) + ahead;
    return StageFraming.covering((
      zoom: target.zoom + ease.zoom.at(t),
      translate: target.translate + Offset(ease.x.at(t), ease.y.at(t)),
    ), size);
  }

  /// Stops moving and rests on the command's final framing.
  void _settle() {
    _ticker.stop();
    _ease = null;
    _creep = null;
    _now = Duration.zero;
  }

  void _onShot() {
    final CameraShot next = widget.shot.value;
    if (next == _command) {
      return;
    }
    final Size? size = _size;
    final bool jump =
        next.move == CameraMove.cut ||
        size == null ||
        (next.shot != _command.shot && next.duration <= Duration.zero);
    final bool reframes = !jump && next.duration > Duration.zero;
    if (!_ticker.isActive) {
      _now = Duration.zero;
    }

    if (jump || reframes) {
      // A new framing starts its creep over; the ease below absorbs the
      // difference.
      const double step = 0.001;
      final _Framing? shown = reframes ? _framingAt(size) : null;
      final _Framing? soon = reframes ? _framingAt(size, ahead: step) : null;
      _command = next;
      _ease = null;
      _creep = _creepTo(next, from: 0, speed: 0);
      if (shown != null && soon != null) {
        final _Framing target = StageFraming.of(
          next.shot,
          size!,
          creep: _creep?.from ?? next.creep,
        );
        final double seconds = _seconds(next.duration);
        Glide left(double from, double later, double to) => Glide(
          from: from - to,
          to: 0,
          speed: (later - from) / step,
          seconds: seconds,
        );
        _ease = (
          zoom: left(shown.zoom, soon.zoom, target.zoom),
          x: left(shown.translate.dx, soon.translate.dx, target.translate.dx),
          y: left(shown.translate.dy, soon.translate.dy, target.translate.dy),
        );
        _easeStart = _now;
      }
    } else {
      final double t = _seconds(_now - _creepStart);
      final Glide? creep = _creepTo(
        next,
        from: _creep?.at(t) ?? _command.creep,
        speed: _creep?.speedAt(t) ?? 0,
      );
      _command = next;
      _creep = creep;
    }
    _creepStart = _now;

    if (_ease == null && _creep == null) {
      _settle();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    // A new command may change the render scale: rebuild once.
    setState(() {});
    _frame.value++;
    widget.view?._moved();
  }

  static Glide? _creepTo(
    CameraShot next, {
    required double from,
    required double speed,
  }) => next.creepDuration <= Duration.zero || from == next.creep
      ? null
      : Glide(
          from: from,
          to: next.creep,
          speed: speed,
          seconds: _seconds(next.creepDuration),
        );

  void _onTick(Duration elapsed) {
    _now = elapsed;
    final bool easing = _ease != null;
    if (easing && _seconds(elapsed - _easeStart) >= _ease!.zoom.seconds) {
      _ease = null;
    }
    if (_creep != null && elapsed - _creepStart >= _command.creepDuration) {
      _creep = null;
    }
    if (_ease == null && _creep == null) {
      _settle();
    }
    if (easing && _ease == null) {
      // The framing is reached: the textures may shrink to it.
      setState(() {});
    }
    _frame.value++;
    widget.view?._moved();
  }

  /// The textures' scale for the command: a bigger one is taken at once, a
  /// smaller one when the pull-back is over (the picture would go soft while
  /// it is still close).
  double _scaleFor(Size size, double dpr) {
    final double wanted = cameraRenderScale(
      StageFraming.of(_command.shot, size).zoom,
      dpr,
    );
    if (_ease == null || wanted > _renderScale) {
      _renderScale = wanted;
    }
    return _renderScale;
  }

  @override
  Widget build(BuildContext context) {
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) {
          return widget.child;
        }
        final Size size = constraints.biggest;
        if (_size != size) {
          if (_size != null) {
            // The framing depends on the aspect: reframe instantly.
            _settle();
          }
          // Inside a build: the view hears it after the frame.
          widget.view?._movedAfterFrame();
        }
        _size = size;
        final double renderScale = _scaleFor(size, dpr);
        return StageRenderScale(
          scale: renderScale,
          child: ClipRect(
            child: ValueListenableBuilder<int>(
              valueListenable: _frame,
              child: widget.child,
              builder: (BuildContext context, int _, Widget? child) {
                final _Framing f = _framingAt(size);
                final Matrix4 matrix = Matrix4.diagonal3Values(
                  f.zoom,
                  f.zoom,
                  1,
                )..setTranslationRaw(f.translate.dx, f.translate.dy, 0);
                return Transform(transform: matrix, child: child);
              },
            ),
          ),
        );
      },
    );
  }
}
