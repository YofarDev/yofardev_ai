import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yofardev_ai/core/design/design.dart';
import 'package:yofardev_ai/core/design/splash/app_splash_overlay.dart';

Widget _harness({
  ValueNotifier<bool>? ready,
  bool waitForReady = true,
  Duration maxWait = const Duration(milliseconds: 3200),
  bool disableAnimations = false,
  VoidCallback? onFinished,
}) {
  return MaterialApp(
    theme: AppTheme.dark,
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        disableAnimations: disableAnimations,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const SizedBox.expand(),
          AppSplashOverlay(
            title: 'Yofardev AI',
            ready: ready,
            waitForReady: waitForReady,
            maxWait: maxWait,
            onFinished: onFinished,
          ),
        ],
      ),
    ),
  );
}

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'waits for ready signal after entrance, then exits and unmounts',
    (WidgetTester tester) async {
      final ValueNotifier<bool> ready = ValueNotifier<bool>(false);
      addTearDown(ready.dispose);
      int finished = 0;

      await tester.pumpWidget(
        _harness(ready: ready, onFinished: () => finished++),
      );
      expect(find.text('Yofardev AI'), findsOneWidget);

      // Entrance finishes, still waiting because stage is not ready yet.
      await tester.pump(AppSplashOverlay.entranceDuration);
      await tester.pump(const Duration(milliseconds: 50));
      expect(finished, 0);
      expect(find.text('Yofardev AI'), findsOneWidget);

      // Stage becomes ready -> exit starts and completes.
      ready.value = true;
      await tester.pump();
      await tester.pump(AppSplashOverlay.exitDuration);
      await tester.pump(const Duration(milliseconds: 50));

      expect(finished, 1);
      expect(find.text('Yofardev AI'), findsNothing);
    },
  );

  testWidgets('exits immediately after entrance when ready is already true', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> ready = ValueNotifier<bool>(true);
    addTearDown(ready.dispose);
    int finished = 0;

    await tester.pumpWidget(
      _harness(ready: ready, onFinished: () => finished++),
    );
    // Start entrance, complete entrance (which starts exit), then complete exit.
    await tester.pump();
    await tester.pump(AppSplashOverlay.entranceDuration);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(AppSplashOverlay.exitDuration);
    await tester.pump(const Duration(milliseconds: 50));

    expect(finished, 1);
    expect(find.text('Yofardev AI'), findsNothing);
  });

  testWidgets('exits after maxWait even if ready never becomes true', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> ready = ValueNotifier<bool>(false);
    addTearDown(ready.dispose);
    int finished = 0;

    await tester.pumpWidget(
      _harness(
        ready: ready,
        maxWait: const Duration(milliseconds: 900),
        onFinished: () => finished++,
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump();
    await tester.pump(AppSplashOverlay.exitDuration);
    await tester.pump(const Duration(milliseconds: 50));

    expect(finished, 1);
    expect(find.text('Yofardev AI'), findsNothing);
  });

  testWidgets('tap skips remaining wait after skipAfter', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> ready = ValueNotifier<bool>(false);
    addTearDown(ready.dispose);
    int finished = 0;

    await tester.pumpWidget(
      _harness(ready: ready, onFinished: () => finished++),
    );
    await tester.pump(AppSplashOverlay.skipAfter);
    await tester.tap(find.text('Yofardev AI'));
    await tester.pump();
    await tester.pump(AppSplashOverlay.exitDuration);
    await tester.pump(const Duration(milliseconds: 50));

    expect(finished, 1);
    expect(find.text('Yofardev AI'), findsNothing);
  });

  testWidgets('respects reduce motion and exits cleanly', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> ready = ValueNotifier<bool>(true);
    addTearDown(ready.dispose);
    int finished = 0;

    await tester.pumpWidget(
      _harness(
        ready: ready,
        disableAnimations: true,
        onFinished: () => finished++,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 50));

    expect(finished, 1);
    expect(find.text('Yofardev AI'), findsNothing);
  });

  testWidgets('exits after entrance when waitForReady is false', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> ready = ValueNotifier<bool>(false);
    addTearDown(ready.dispose);
    int finished = 0;

    await tester.pumpWidget(
      _harness(ready: ready, waitForReady: false, onFinished: () => finished++),
    );
    await tester.pump();
    await tester.pump(AppSplashOverlay.entranceDuration);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(AppSplashOverlay.exitDuration);
    await tester.pump(const Duration(milliseconds: 50));

    expect(finished, 1);
    expect(find.text('Yofardev AI'), findsNothing);
  });
}
