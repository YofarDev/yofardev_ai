import 'dart:math' as math;
import 'dart:ui';

import '../../../../core/models/performance/shot.dart';

/// A camera framing of the stage: `p' = zoom * p + translate` (stage px).
typedef StageFrame = ({double zoom, Offset translate});

/// Where a [Shot] puts the stage, as pure geometry.
///
/// A shot is a rect of the drawn stage's artboard (`stage.riv`, 832 x 1248:
/// the head between y 535 and 802, the body down to the bottom edge). The
/// stage view draws the artboard with `Fit.cover`, centred, in the whole stage
/// box, so the rect maps to the stage on any aspect.
///
/// The framing is the transform of the stage's child, in stage pixels with
/// the origin at the stage's top-left:
///
/// ```text
/// p' = zoom * p + translate
/// ```
///
/// that is the matrix `[zoom 0 0 tx; 0 zoom 0 ty; 0 0 1 0; 0 0 0 1]` (scale
/// first, then move by `translate`), the one [Transform] applies.
abstract final class StageFraming {
  /// The size of the drawn stage's artboard.
  static const Size artboard = Size(832, 1248);

  /// No zoom, no move: the stage as the stage view lays it out.
  static const StageFrame identity = (zoom: 1, translate: Offset.zero);

  /// The focus sits at this fraction of the viewport's height (headroom).
  static const double focusHeight = 0.45;

  /// [shot]'s rect in artboard space; `wide` is the whole artboard.
  static Rect rectOf(Shot shot) {
    switch (shot) {
      case Shot.wide:
        return Offset.zero & artboard;
      case Shot.medium:
        return const Rect.fromLTRB(192, 470, 652, 1180);
      case Shot.closeUp:
        return const Rect.fromLTRB(242, 500, 602, 900);
      case Shot.propInsert:
        return const Rect.fromLTRB(212, 760, 612, 1248);
    }
  }

  /// The most [shot] may zoom before its creep (1 for `wide`): past 1.5 in
  /// all the drawings go soft.
  static double capOf(Shot shot) {
    switch (shot) {
      case Shot.wide:
        return 1;
      case Shot.medium:
        return 1.25;
      case Shot.closeUp:
        return 1.4;
      case Shot.propInsert:
        return 1.4;
    }
  }

  /// The framing of [shot] on a [stage] box.
  ///
  /// `zoom` = min(cap, stage height / rect height, stage width / rect width),
  /// never below 1, times `1 + creep` (the push-in since the last cut). The
  /// rect's centre goes to the viewport's centre column and to
  /// [focusHeight] of its height; `translate` is then clamped so the zoomed
  /// stage always covers the viewport (no edge shows). `wide` is the identity
  /// whatever the creep.
  static StageFrame of(Shot shot, Size stage, {double creep = 0}) {
    if (shot == Shot.wide || stage.isEmpty) {
      return identity;
    }
    final double scale = stageScale(stage);
    final Offset origin = _origin(stage, scale);
    final Rect rect = rectOf(shot);
    final double rectWidth = rect.width * scale;
    final double rectHeight = rect.height * scale;
    final Offset centre = origin + rect.center * scale;

    final double fit = math.min(
      capOf(shot),
      math.min(stage.height / rectHeight, stage.width / rectWidth),
    );
    final double zoom = math.max(1, fit) * (1 + creep);

    final double x = (stage.width / 2 - zoom * centre.dx).clamp(
      stage.width * (1 - zoom),
      0.0,
    );
    final double y = (stage.height * focusHeight - zoom * centre.dy).clamp(
      stage.height * (1 - zoom),
      0.0,
    );
    return (zoom: zoom, translate: Offset(x, y));
  }

  /// [frame] kept on the stage: no zoom below 1, no edge in the viewport.
  static StageFrame covering(StageFrame frame, Size stage) {
    final double zoom = math.max(1, frame.zoom);
    return (
      zoom: zoom,
      translate: Offset(
        frame.translate.dx.clamp(stage.width * (1 - zoom), 0.0),
        frame.translate.dy.clamp(stage.height * (1 - zoom), 0.0),
      ),
    );
  }

  /// How many stage px one artboard px covers under [frame]: the cover scale
  /// times the camera's zoom (0 on an empty stage).
  static double stageScale(Size stage, [StageFrame frame = identity]) {
    if (stage.isEmpty) {
      return 0;
    }
    return math.max(
          stage.width / artboard.width,
          stage.height / artboard.height,
        ) *
        frame.zoom;
  }

  /// The artboard's top-left on the stage: centred, so negative on the axis
  /// the cover fit crops.
  static Offset _origin(Size stage, double scale) => Offset(
    (stage.width - artboard.width * scale) / 2,
    (stage.height - artboard.height * scale) / 2,
  );

  /// An artboard point [p] (stage artboard px, its top-left at 0, 0) in
  /// stage-local px: through the stage view's fit (cover, centred, on the
  /// whole [stage] box), then the camera's [frame]
  /// (`p' = zoom * p + translate`).
  static Offset artboardToStage(
    Offset p,
    Size stage, {
    StageFrame frame = identity,
  }) {
    final double scale = stageScale(stage);
    final Offset onStage = _origin(stage, scale) + p * scale;
    return onStage * frame.zoom + frame.translate;
  }
}

/// The scale of the Rive textures while the camera frames a shot of [zoom]:
/// the texture grows with the zoom up to 3 physical pixels per layout pixel
/// (`max(1, 3 / devicePixelRatio)`), never below 1. At a device pixel ratio
/// of 3 or more the texture stays at screen size, and so it does just below:
/// a gain under [minRenderGain] is not worth making new textures as a glide
/// starts.
double cameraRenderScale(double zoom, double devicePixelRatio) {
  final double cap = devicePixelRatio > 0
      ? math.max(1, 3 / devicePixelRatio)
      : 1;
  return cap < minRenderGain ? 1 : math.max(1, math.min(zoom, cap));
}

/// The least a bigger texture must be able to gain ([cameraRenderScale]).
const double minRenderGain = 1.15;
