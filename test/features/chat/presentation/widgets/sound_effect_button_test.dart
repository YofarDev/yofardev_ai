import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/features/chat/presentation/widgets/chat_message_item.dart';

import '../../../../helpers/fake_audio_players.dart';
import '../../../../helpers/golden_test_helper.dart';

void main() {
  const String url = 'assets/sound_effects/batmanTheme.wav';

  late FakeAudioPlayersPlatform platform;

  setUp(() => platform = FakeAudioPlayersPlatform.install());

  Widget message() => GoldenTestHelper.makeTestableWidget(
    child: ChatMessageItem(
      entries: <ChatEntry>[
        ChatEntry(
          id: '1',
          entryType: EntryType.yofardev,
          body: '{"message": "Hi", "soundEffect": "batmanTheme"}',
          timestamp: DateTime(2026),
        ),
      ],
      index: 0,
      isTyping: false,
      showEverything: false,
      isStreaming: false,
      limitParameterSize: (String text, bool _) => text,
    ),
  );

  Future<void> tap(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.volume_up_outlined));
    await tester.runAsync(pumpEventQueue);
  }

  testWidgets('plays the effect, always on the same player', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(message());

    await tap(tester);
    await tap(tester);

    expect(platform.playingUrls, <String>[url]);
    expect(platform.livePlayers, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(pumpEventQueue);
    expect(platform.livePlayers, 0);
  });

  testWidgets('stops when the phone locks', (WidgetTester tester) async {
    await tester.pumpWidget(message());
    await tap(tester);
    expect(platform.isPlaying(url), isTrue);

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.runAsync(pumpEventQueue);

    expect(platform.playingUrls, isEmpty);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}
