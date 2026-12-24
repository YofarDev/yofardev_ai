import 'dart:ui' show Offset;

import 'package:rive/rive.dart';

import '../../rive/avatar_rive_contract.dart';

/// Reads the avatar file's `MouthAnchor` (contract v13: a named `Node` at the
/// centre of the lips, inside the head's turn pivot) the way
/// `AvatarTapZones` reads `HitHead`: `artboard.component(name)` and its
/// `worldTransform`.
///
/// [read] gives the anchor's world translation in artboard px (the
/// artboard's bounds' top-left at 0, 0); null when the file has no
/// `MouthAnchor` (an older avatar).
class MouthAnchorReader {
  MouthAnchorReader(
    Artboard artboard, {
    String name = node,
    this.local = Offset.zero,
  }) : _anchor = artboard.component(name),
       _bounds = artboard.bounds;

  /// The mouth from the node, in the node's own space.
  final Offset local;

  /// The contract v13 name of the mouth's node.
  static const String node = AvatarRiveContract.mouthAnchorNode;

  final Component? _anchor;
  final AABB _bounds;

  /// Whether the file has the anchor.
  bool get found => _anchor != null;

  /// The anchor now, or null without one.
  Offset? read() {
    final Component? anchor = _anchor;
    if (anchor == null) {
      return null;
    }
    final Mat2D world = anchor.worldTransform;
    return translationOf(world, _bounds) +
        Offset(
          world[0] * local.dx + world[2] * local.dy,
          world[1] * local.dx + world[3] * local.dy,
        );
  }

  void dispose() => _anchor?.dispose();

  /// The translation of a world transform [world] (`[a b c d tx ty]`) in
  /// artboard px, relative to the artboard [bounds]' top-left.
  static Offset translationOf(Mat2D world, AABB bounds) =>
      Offset(world[4] - bounds.left, world[5] - bounds.top);
}
