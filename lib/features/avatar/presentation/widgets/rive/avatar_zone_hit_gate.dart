import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:rive/rive.dart';

/// Where the stage claims a pointer.
///
/// Its [RiveWidget] (hit-testing [RiveHitTestBehavior.transparent]) hears every
/// pointer; the gate claims one (stops it reaching what lies below) only where
/// [claims] says it lands on something that answers a touch.
class AvatarZoneHitGate extends SingleChildRenderObjectWidget {
  const AvatarZoneHitGate({
    super.key,
    required this.claims,
    required super.child,
  });

  /// Whether a pointer at [Offset] (local, in a box of [Size]) lands on
  /// something that answers.
  final bool Function(Offset local, Size size) claims;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderAvatarZoneHitGate(claims);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderAvatarZoneHitGate renderObject,
  ) {
    renderObject.claims = claims;
  }
}

/// [AvatarZoneHitGate]'s render object.
class RenderAvatarZoneHitGate extends RenderProxyBox {
  RenderAvatarZoneHitGate(this.claims);

  bool Function(Offset local, Size size) claims;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) {
      return false;
    }
    // The Rive widget is transparent: it joins the result when one of its
    // listeners is hit, and never stops the pointer.
    hitTestChildren(result, position: position);
    if (!claims(position, size)) {
      return false;
    }
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
