import 'dart:ui' show SemanticsAction;

import 'package:flutter/semantics.dart' show SemanticsData;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pass the interactive control, not its glyph.
void expectAccessibleButton(
  WidgetTester tester,
  Finder control,
  String label, {
  bool enabled = true,
  bool? selected,
  double minimum = 48,
}) {
  final SemanticsData node = tester.getSemantics(control).getSemanticsData();
  expect(label.trim(), isNotEmpty);
  expect(<String>[node.label, node.tooltip], contains(label));
  expect(node.flagsCollection.isButton, isTrue);
  expect(node.flagsCollection.isEnabled.toBoolOrNull(), enabled);
  expect(node.hasAction(SemanticsAction.tap), enabled);
  if (selected != null) {
    expect(node.flagsCollection.isSelected.toBoolOrNull(), selected);
  }
  expect(node.rect.shortestSide, greaterThanOrEqualTo(minimum), reason: label);
  if (enabled) expect(control.hitTestable(), findsOneWidget);
}

/// Use the opaque surface behind the fill. This checks solid colors only.
void expectContrast(
  Color foreground,
  Color background, {
  required Color surface,
  double minimum = 4.5,
}) {
  expect(surface.a, 1.0);
  final Color fill = Color.alphaBlend(background, surface);
  final double front = Color.alphaBlend(foreground, fill).computeLuminance();
  final double back = fill.computeLuminance();
  final double ratio = (front + 0.05) / (back + 0.05);
  expect(ratio < 1 ? 1 / ratio : ratio, greaterThanOrEqualTo(minimum));
}

/// Capture the isolated transition with reduced motion enabled.
Future<void> expectReducedMotion(
  WidgetTester tester,
  VoidCallback trigger,
) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pump();
  trigger();
  await tester.pump();
  expect(
    tester.binding.transientCallbackCount,
    0,
    reason: 'Unexpected active animation after reduced-motion update',
  );
}
