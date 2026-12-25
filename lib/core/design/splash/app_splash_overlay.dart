import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../context_ext.dart';

/// Full-screen animated splash overlay that bridges the native launch screen
/// (`#16121D`) and the live Ghibli stage.
///
/// Mirrors the launcher icon's speech bubble and avatar bust using vector
/// layers so the bubble pops from its tail, clouds drift across the sky, the
/// avatar peeks up with follow-through, and sparkles glint around the rim.
/// Once both the entrance choreography has played and [ready] is `true` (or
/// [maxWait] elapses), the overlay lifts and fades out to reveal the app,
/// then unmounts itself completely (zero tickers left running).
class AppSplashOverlay extends StatefulWidget {
  const AppSplashOverlay({
    super.key,
    required this.title,
    this.ready,
    this.waitForReady = true,
    this.maxWait = const Duration(milliseconds: 3200),
    this.onFinished,
  });

  /// Displayed wordmark below the bubble (e.g. `Yofardev AI`).
  final String title;

  /// Signals that the underlying stage has rendered its first scene.
  /// Ignored when [waitForReady] is `false`.
  final ValueListenable<bool>? ready;

  /// Whether exit should wait for [ready] after the entrance completes.
  final bool waitForReady;

  /// Maximum time the splash stays waiting for [ready] before exiting anyway.
  final Duration maxWait;

  /// Called once after the exit transition finishes and the overlay is gone.
  final VoidCallback? onFinished;

  /// Asset path of the avatar bust rendered inside the speech bubble.
  static const String avatarAsset = 'assets/splash_avatar.webp';

  /// Normal duration of the entrance choreography.
  static const Duration entranceDuration = Duration(milliseconds: 1450);

  /// Normal duration of the exit reveal.
  static const Duration exitDuration = Duration(milliseconds: 480);

  /// Earliest elapsed time at which a tap skips the remaining hold.
  static const Duration skipAfter = Duration(milliseconds: 400);

  @override
  State<AppSplashOverlay> createState() => _AppSplashOverlayState();
}

/// Colors lifted from the launcher icon master (`assets/icon/src/make_icon.py`)
/// so the splash bubble matches the app icon faithfully.
abstract final class _SplashPalette {
  static const Color iconRose = Color(0xFFE98EA4);
  static const Color bubbleCream = Color(0xFFFFF7E8);
  static const Color skyTop = Color(0xFF84C0DE);
  static const Color skyBottom = Color(0xFFCEE6E8);
  static const Color cloud = Color(0xFFFAF6E8);
  static const Color bubbleShade = Color(0x2816121D);
  static const Color rimGloss = Color(0x44FFFFFF);
}

class _AppSplashOverlayState extends State<AppSplashOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _ambient;
  late final AnimationController _exit;

  Timer? _safetyTimer;
  Timer? _skipTimer;
  bool _reduceMotion = false;
  bool _initialized = false;
  bool _entranceComplete = false;
  bool _stageReady = false;
  bool _exiting = false;
  bool _done = false;
  bool _canSkip = false;
  bool _showWaitingDots = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: AppSplashOverlay.entranceDuration,
    )..addStatusListener(_onEntranceStatus);
    _ambient = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _exit = AnimationController(
      vsync: this,
      duration: AppSplashOverlay.exitDuration,
    )..addStatusListener(_onExitStatus);

    _stageReady = !widget.waitForReady || (widget.ready?.value ?? false);
    widget.ready?.addListener(_onReadyChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _entrance.duration = const Duration(milliseconds: 260);
      _exit.duration = const Duration(milliseconds: 220);
      _canSkip = true;
    } else {
      _ambient.repeat();
      _skipTimer = Timer(AppSplashOverlay.skipAfter, () {
        if (mounted && !_exiting) {
          _canSkip = true;
        }
      });
    }
    _safetyTimer = Timer(
      _reduceMotion ? const Duration(milliseconds: 800) : widget.maxWait,
      _startExit,
    );
    _entrance.forward();
  }

  @override
  void didUpdateWidget(AppSplashOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready != oldWidget.ready) {
      oldWidget.ready?.removeListener(_onReadyChanged);
      widget.ready?.addListener(_onReadyChanged);
      _onReadyChanged();
    }
  }

  void _onReadyChanged() {
    final bool ready = !widget.waitForReady || (widget.ready?.value ?? false);
    if (ready && !_stageReady) {
      _stageReady = true;
      if (_entranceComplete) {
        _startExit();
      }
    }
  }

  void _onEntranceStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) {
      return;
    }
    _entranceComplete = true;
    if (_stageReady) {
      _startExit();
    } else if (!_showWaitingDots) {
      setState(() => _showWaitingDots = true);
    }
  }

  void _startExit() {
    if (!mounted || _exiting || _done) {
      return;
    }
    _safetyTimer?.cancel();
    _skipTimer?.cancel();
    setState(() => _exiting = true);
    _exit.forward();
  }

  void _onExitStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) {
      return;
    }
    _ambient.stop();
    setState(() => _done = true);
    widget.onFinished?.call();
  }

  void _handleTap() {
    if (_canSkip && !_exiting && !_done) {
      _startExit();
    }
  }

  @override
  void dispose() {
    widget.ready?.removeListener(_onReadyChanged);
    _safetyTimer?.cancel();
    _skipTimer?.cancel();
    _entrance.dispose();
    _ambient.dispose();
    _exit.dispose();
    super.dispose();
  }

  double _interval(double t, double start, double end, Curve curve) {
    if (t <= start) return 0;
    if (t >= end) return 1;
    return curve.transform((t - start) / (end - start));
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return const SizedBox.shrink();
    }

    final Color bg = context.tokens.background;
    final Color accent = context.tokens.scene.accent;
    final Color onSurface = context.colors.onSurface;
    final TextStyle? displayStyle = context.text.displaySmall;
    final Size screen = MediaQuery.sizeOf(context);
    final double bubbleSize = (screen.shortestSide * 0.48).clamp(156.0, 224.0);

    return IgnorePointer(
      ignoring: _exiting,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: Semantics(
          label: widget.title,
          container: true,
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              _entrance,
              _ambient,
              _exit,
            ]),
            builder: (BuildContext context, Widget? child) {
              final double e = _entrance.value;
              final double a = _ambient.value;
              final double x = _exit.value;
              final double exitCurve = Curves.easeInOutCubic.transform(x);
              final double backdropAlpha = 1.0 - exitCurve;

              final double glowIn = _reduceMotion
                  ? e
                  : _interval(e, 0.0, 0.34, Curves.easeOutCubic);
              final double bubbleScaleIn = _reduceMotion
                  ? 1.0
                  : _interval(e, 0.04, 0.44, Curves.easeOutBack);
              final double bubbleFadeIn = _reduceMotion
                  ? e
                  : _interval(e, 0.04, 0.22, Curves.easeOut);
              final double bubbleTiltIn = _reduceMotion
                  ? 0.0
                  : (1.0 - _interval(e, 0.04, 0.48, Curves.easeOutBack)) *
                        -0.09;
              final double bustRiseIn = _reduceMotion
                  ? 1.0
                  : _interval(e, 0.16, 0.56, Curves.easeOutBack);
              final double wordmarkIn = _reduceMotion
                  ? e
                  : _interval(e, 0.34, 0.68, Curves.easeOutCubic);

              final double phase = a * math.pi * 2;
              final double bob = _reduceMotion ? 0.0 : math.sin(phase) * 3.8;
              final double haloPulse = _reduceMotion
                  ? 1.0
                  : 1.0 + math.sin(phase) * 0.055;
              final double exitLift = _reduceMotion ? 0.0 : -18.0 * exitCurve;
              final double exitScale = _reduceMotion
                  ? 1.0
                  : 1.0 + 0.07 * exitCurve;
              final double contentOpacity = 1.0 - exitCurve;

              final double backCloudShift = _reduceMotion
                  ? 0.0
                  : math.sin(phase) * 0.016 * bubbleSize;
              final double frontCloudShift = _reduceMotion
                  ? 0.0
                  : math.cos(phase) * 0.011 * bubbleSize;

              return Material(
                type: MaterialType.transparency,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: bg.withValues(alpha: backdropAlpha),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // Ambient warm glow echoing both the scene accent and the
                      // launcher icon's rose backdrop.
                      Center(
                        child: Transform.scale(
                          scale:
                              (0.75 + 0.25 * glowIn) *
                              haloPulse *
                              (1.0 + 0.14 * exitCurve),
                          child: Opacity(
                            opacity: (glowIn * (1.0 - exitCurve)).clamp(
                              0.0,
                              1.0,
                            ),
                            child: _AmbientHalo(
                              diameter: bubbleSize * 2.15,
                              accent: accent,
                            ),
                          ),
                        ),
                      ),
                      // Main lockup: speech bubble + wordmark + optional waiting dots.
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              ExcludeSemantics(
                                child: Transform.translate(
                                  offset: Offset(0, bob + exitLift),
                                  child: Transform.scale(
                                    scale: exitScale,
                                    child: Opacity(
                                      opacity: (bubbleFadeIn * contentOpacity)
                                          .clamp(0.0, 1.0),
                                      child: SizedBox.square(
                                        dimension: bubbleSize,
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: <Widget>[
                                            Transform.rotate(
                                              angle: bubbleTiltIn,
                                              alignment: const Alignment(
                                                -0.76,
                                                0.84,
                                              ),
                                              child: Transform.scale(
                                                scale: bubbleScaleIn,
                                                alignment: const Alignment(
                                                  -0.76,
                                                  0.84,
                                                ),
                                                child: _AnimatedSpeechBubble(
                                                  size: bubbleSize,
                                                  bustRise: bustRiseIn,
                                                  backCloudShift:
                                                      backCloudShift,
                                                  frontCloudShift:
                                                      frontCloudShift,
                                                  avatarWidget: child!,
                                                ),
                                              ),
                                            ),
                                            if (!_reduceMotion) ...<Widget>[
                                              _Sparkle(
                                                left: bubbleSize * 0.80,
                                                top: bubbleSize * 0.03,
                                                size: bubbleSize * 0.16,
                                                color: accent,
                                                progress: _interval(
                                                  e,
                                                  0.30,
                                                  0.62,
                                                  Curves.easeOutBack,
                                                ),
                                                twinkle:
                                                    0.84 +
                                                    0.16 *
                                                        math.sin(phase + 0.8),
                                              ),
                                              _Sparkle(
                                                left: bubbleSize * 0.94,
                                                top: bubbleSize * 0.21,
                                                size: bubbleSize * 0.105,
                                                color:
                                                    _SplashPalette.bubbleCream,
                                                progress: _interval(
                                                  e,
                                                  0.38,
                                                  0.68,
                                                  Curves.easeOutBack,
                                                ),
                                                twinkle:
                                                    0.85 +
                                                    0.15 *
                                                        math.sin(phase + 2.4),
                                              ),
                                              _Sparkle(
                                                left: -bubbleSize * 0.03,
                                                top: bubbleSize * 0.20,
                                                size: bubbleSize * 0.115,
                                                color: _SplashPalette.iconRose,
                                                progress: _interval(
                                                  e,
                                                  0.42,
                                                  0.72,
                                                  Curves.easeOutBack,
                                                ),
                                                twinkle:
                                                    0.82 +
                                                    0.18 *
                                                        math.sin(phase + 4.1),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: bubbleSize * 0.12),
                              Transform.translate(
                                offset: Offset(
                                  0,
                                  _reduceMotion
                                      ? 0.0
                                      : (1.0 - wordmarkIn) * 16.0 +
                                            12.0 * exitCurve,
                                ),
                                child: Opacity(
                                  opacity: (wordmarkIn * contentOpacity).clamp(
                                    0.0,
                                    1.0,
                                  ),
                                  child: Text(
                                    widget.title,
                                    textAlign: TextAlign.center,
                                    style: displayStyle?.copyWith(
                                      color: onSurface,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: _reduceMotion
                                          ? 0.2
                                          : 0.2 + (1.0 - wordmarkIn) * 1.4,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                height: 10,
                                child: AnimatedOpacity(
                                  opacity: _showWaitingDots && !_exiting
                                      ? 1.0
                                      : 0.0,
                                  duration: const Duration(milliseconds: 180),
                                  child: _WaitingDots(
                                    phase: phase,
                                    accent: accent,
                                    reduceMotion: _reduceMotion,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
            child: Image.asset(
              AppSplashOverlay.avatarAsset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stack) =>
                      const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}

class _AmbientHalo extends StatelessWidget {
  const _AmbientHalo({required this.diameter, required this.accent});

  final double diameter;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: diameter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[
              Color.lerp(
                accent,
                _SplashPalette.iconRose,
                0.42,
              )!.withValues(alpha: 0.30),
              _SplashPalette.iconRose.withValues(alpha: 0.11),
              accent.withValues(alpha: 0.0),
            ],
            stops: const <double>[0.0, 0.48, 1.0],
          ),
        ),
      ),
    );
  }
}

class _AnimatedSpeechBubble extends StatelessWidget {
  const _AnimatedSpeechBubble({
    required this.size,
    required this.bustRise,
    required this.backCloudShift,
    required this.frontCloudShift,
    required this.avatarWidget,
  });

  final double size;
  final double bustRise;
  final double backCloudShift;
  final double frontCloudShift;
  final Widget avatarWidget;

  // Coordinates copied from assets/icon/src/make_icon.py (1024x1024 master)
  // so the splash bubble matches the launcher icon pixel-for-pixel.
  static const double _ref = 1024.0;
  static const double _bustLeft = 132.3 / _ref;
  static const double _bustTop = 137.9 / _ref;
  static const double _bustWidth = 759.3 / _ref;
  static const double _bustHeight = 844.4 / _ref;

  @override
  Widget build(BuildContext context) {
    final _BubbleClipper clipper = _BubbleClipper();
    final double bustOffsetY = (1.0 - bustRise) * size * 0.22;
    final double bustScale = 0.90 + 0.10 * bustRise.clamp(0.0, 1.15);

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        // Soft drop shadow + cream outer rim.
        Positioned.fill(
          child: CustomPaint(painter: _BubbleRimPainter(size: size)),
        ),
        // Clipped sky, drifting clouds, avatar bust and subtle gloss.
        Positioned.fill(
          child: ClipPath(
            clipper: clipper,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                CustomPaint(
                  painter: _BubbleSkyAndCloudsPainter(
                    backShift: backCloudShift,
                    frontShift: frontCloudShift,
                  ),
                ),
                Positioned(
                  left: _bustLeft * size,
                  top: _bustTop * size,
                  width: _bustWidth * size,
                  height: _bustHeight * size,
                  child: Transform.translate(
                    offset: Offset(0, bustOffsetY),
                    child: Transform.scale(
                      scale: bustScale,
                      alignment: Alignment.bottomCenter,
                      child: Opacity(
                        opacity: bustRise.clamp(0.0, 1.0),
                        child: avatarWidget,
                      ),
                    ),
                  ),
                ),
                const CustomPaint(painter: _BubbleHighlightPainter()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Path _buildBubblePath(Size size) {
  final double sx = size.width / 1024.0;
  final double sy = size.height / 1024.0;
  final Path oval = Path()
    ..addOval(Rect.fromLTRB(92 * sx, 92 * sy, 932 * sx, 890 * sy));
  final Path tail = Path()
    ..moveTo(190 * sx, 700 * sy)
    ..lineTo(120 * sx, 940 * sy)
    ..lineTo(420 * sx, 850 * sy)
    ..close();
  return Path.combine(PathOperation.union, oval, tail);
}

class _BubbleClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => _buildBubblePath(size);

  @override
  bool shouldReclip(_BubbleClipper oldClipper) => false;
}

class _BubbleRimPainter extends CustomPainter {
  const _BubbleRimPainter({required this.size});

  final double size;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final Path path = _buildBubblePath(canvasSize);
    final double s = size / 1024.0;

    // Grounded soft shadow beneath the floating bubble.
    canvas.drawPath(
      path.shift(Offset(0, 18 * s)),
      Paint()
        ..color = _SplashPalette.bubbleShade
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 26 * s),
    );

    // Cream rim stroke + fill matching the rounded edge in make_icon.py.
    canvas.drawPath(
      path,
      Paint()
        ..color = _SplashPalette.bubbleCream
        ..style = PaintingStyle.stroke
        ..strokeWidth = 34 * s
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(path, Paint()..color = _SplashPalette.bubbleCream);
  }

  @override
  bool shouldRepaint(_BubbleRimPainter oldDelegate) => oldDelegate.size != size;
}

class _BubbleSkyAndCloudsPainter extends CustomPainter {
  const _BubbleSkyAndCloudsPainter({
    required this.backShift,
    required this.frontShift,
  });

  final double backShift;
  final double frontShift;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_SplashPalette.skyTop, _SplashPalette.skyBottom],
        ).createShader(bounds),
    );

    final double s = size.width / 1024.0;
    final Paint cloudPaint = Paint()..color = _SplashPalette.cloud;

    // Back clouds (drift together slowly).
    canvas.drawCircle(
      Offset(190 * s + backShift, 700 * s),
      110 * s,
      cloudPaint,
    );
    canvas.drawCircle(
      Offset(300 * s + backShift, 660 * s),
      120 * s,
      cloudPaint,
    );
    canvas.drawCircle(
      Offset(760 * s + backShift * 0.85, 690 * s),
      110 * s,
      cloudPaint,
    );
    canvas.drawCircle(
      Offset(860 * s + backShift * 0.85, 720 * s),
      130 * s,
      cloudPaint,
    );
    // Front low cloud.
    canvas.drawCircle(
      Offset(520 * s + frontShift, 800 * s),
      200 * s,
      cloudPaint,
    );
  }

  @override
  bool shouldRepaint(_BubbleSkyAndCloudsPainter oldDelegate) =>
      oldDelegate.backShift != backShift ||
      oldDelegate.frontShift != frontShift;
}

class _BubbleHighlightPainter extends CustomPainter {
  const _BubbleHighlightPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double sx = size.width / 1024.0;
    final double sy = size.height / 1024.0;
    final Rect arcRect = Rect.fromLTRB(122 * sx, 122 * sy, 902 * sx, 860 * sy);
    canvas.drawArc(
      arcRect,
      math.pi * 1.13,
      math.pi * 0.34,
      false,
      Paint()
        ..color = _SplashPalette.rimGloss
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8 * sx
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BubbleHighlightPainter oldDelegate) => false;
}

class _Sparkle extends StatelessWidget {
  const _Sparkle({
    required this.left,
    required this.top,
    required this.size,
    required this.color,
    required this.progress,
    required this.twinkle,
  });

  final double left;
  final double top;
  final double size;
  final Color color;
  final double progress;
  final double twinkle;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0.001) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: left,
      top: top,
      width: size,
      height: size,
      child: Opacity(
        opacity: (progress * twinkle).clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: (1.0 - progress) * -0.9,
          child: Transform.scale(
            scale: progress,
            child: CustomPaint(painter: _Star4Painter(color: color)),
          ),
        ),
      ),
    );
  }
}

/// Concave four-point sparkle matching the UI-kit `star4` motif in
/// `rive/tools/gen_ui_kit.py`.
class _Star4Painter extends CustomPainter {
  const _Star4Painter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final double rx = size.width / 2;
    final double ry = size.height / 2;
    const double pinch = 0.24;

    final Path path = Path()
      ..moveTo(cx, cy - ry)
      ..quadraticBezierTo(cx + rx * pinch, cy - ry * pinch, cx + rx, cy)
      ..quadraticBezierTo(cx + rx * pinch, cy + ry * pinch, cx, cy + ry)
      ..quadraticBezierTo(cx - rx * pinch, cy + ry * pinch, cx - rx, cy)
      ..quadraticBezierTo(cx - rx * pinch, cy - ry * pinch, cx, cy - ry)
      ..close();

    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Star4Painter oldDelegate) => oldDelegate.color != color;
}

class _WaitingDots extends StatelessWidget {
  const _WaitingDots({
    required this.phase,
    required this.accent,
    required this.reduceMotion,
  });

  final double phase;
  final Color accent;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(3, (int i) {
        final double wave = reduceMotion
            ? 0.7
            : 0.35 + 0.65 * (0.5 + 0.5 * math.sin(phase * 2.0 - i * 0.9));
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Opacity(
            opacity: wave.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 6),
            ),
          ),
        );
      }),
    );
  }
}
