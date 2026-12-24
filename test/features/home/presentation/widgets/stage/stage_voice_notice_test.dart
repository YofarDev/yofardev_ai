import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/failure.dart';
import 'package:yofardev_ai/features/home/presentation/widgets/stage/stage_voice_notice.dart';
import 'package:yofardev_ai/features/sound/sound.dart';

import '../../../../../helpers/golden_test_helper.dart';
import '../../../../sound/fake_tts_engine_status_service.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    FakeTtsEngineStatusService? engine,
  ) async {
    await tester.pumpWidget(
      GoldenTestHelper.makeTestableWidget(
        locale: const Locale('en'),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: StageVoiceNotice(engine: engine),
        ),
      ),
    );
    // The extracting state has an indeterminate progress bar, so settle only
    // the switcher's entrance animation (pumpAndSettle would never return).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('no engine: nothing', (WidgetTester tester) async {
    await pump(tester, null);

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('voice'), findsNothing);
  });

  testWidgets('shows while installing, with the bundled source', (
    WidgetTester tester,
  ) async {
    final FakeTtsEngineStatusService engine = FakeTtsEngineStatusService(
      const TtsEngineStatus.extracting(),
    );
    await pump(tester, engine);

    expect(find.textContaining('Preparing the voice'), findsOneWidget);
    expect(find.textContaining('Installing…'), findsOneWidget);
    expect(find.textContaining('Trevor'), findsOneWidget);
    expect(find.textContaining('Marius'), findsOneWidget);

    engine.emit(const TtsEngineStatus.downloading(0.6));
    await tester.pumpAndSettle();
    expect(find.textContaining('Downloading… 60%'), findsOneWidget);
  });

  testWidgets('hides once ready, and never shows a plain load', (
    WidgetTester tester,
  ) async {
    final FakeTtsEngineStatusService engine = FakeTtsEngineStatusService(
      const TtsEngineStatus.loading(),
    );
    await pump(tester, engine);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    engine.emit(const TtsEngineStatus.extracting());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Installing…'), findsOneWidget);

    engine.emit(const TtsEngineStatus.ready());
    await tester.pumpAndSettle();
    expect(find.textContaining('Preparing the voice'), findsNothing);
  });

  testWidgets('failed: Retry installs again', (WidgetTester tester) async {
    final FakeTtsEngineStatusService engine = FakeTtsEngineStatusService(
      const TtsEngineStatus.failed(NetworkFailure('offline')),
    );
    await pump(tester, engine);

    await tester.tap(find.text('Retry'));
    expect(engine.installs, 1);
  });

  testWidgets('Hide dismisses it for the session', (WidgetTester tester) async {
    final FakeTtsEngineStatusService engine = FakeTtsEngineStatusService(
      const TtsEngineStatus.downloading(0.2),
    );
    await pump(tester, engine);

    await tester.tap(find.byTooltip('Hide'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Preparing the voice'), findsNothing);

    engine.emit(const TtsEngineStatus.downloading(0.3));
    await tester.pumpAndSettle();
    expect(find.textContaining('Preparing the voice'), findsNothing);
  });
}
