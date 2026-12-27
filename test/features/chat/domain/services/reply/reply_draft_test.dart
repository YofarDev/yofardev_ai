import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/features/chat/domain/services/reply/reply_draft.dart';

ChatEntry _entry(String id, EntryType type) =>
    ChatEntry(id: id, entryType: type, body: id, timestamp: DateTime(2026));

void main() {
  late ReplyDraft draft;

  setUp(() {
    draft = ReplyDraft(
      Chat(entries: <ChatEntry>[_entry('prompt', EntryType.user)]),
    );
  });

  test('joins its sentences in the last entry of the chat', () {
    draft
      ..addReasoning('Let me think.')
      ..addSentence('Hello.')
      ..addSentence('How are you?');

    expect(draft.chat.entries, hasLength(2));
    expect(draft.chat.entries.last.body, 'Hello. How are you?');
    expect(draft.chat.entries.last.reasoning, 'Let me think.');
  });

  test('stays after the tool entries added while it is written', () {
    draft
      ..addSentence('One moment.')
      ..insertBefore(<ChatEntry>[_entry('tool', EntryType.functionCalling)])
      ..startRound()
      ..addSentence('It rains.');

    expect(draft.chat.entries.map((ChatEntry entry) => entry.body), <String>[
      'prompt',
      'tool',
      'It rains.',
    ]);
  });

  test('keeps the text of the last round on screen until the next one', () {
    draft
      ..addSentence('One moment.')
      ..startRound();

    expect(draft.chat.entries.last.body, 'One moment.');
  });

  for (final String? json in <String?>[null, '{"text":""}']) {
    test('an empty last round ($json) keeps what was said before the tool', () {
      draft
        ..addSentence('One moment.')
        ..insertBefore(<ChatEntry>[_entry('tool', EntryType.functionCalling)])
        ..startRound()
        ..fullJson = json;

      expect(draft.text, isEmpty);
      expect(draft.complete(), isFalse);
      expect(draft.chat.entries.map((ChatEntry entry) => entry.body), <String>[
        'prompt',
        'tool',
        'One moment.',
      ]);
    });
  }

  test('stores the full JSON when the provider sent it', () {
    draft
      ..addSentence('Hello.')
      ..fullJson = '{"message":"Hello."}';

    expect(draft.complete(), isTrue);
    expect(draft.chat.entries.last.body, '{"message":"Hello."}');
  });

  test('leaves the chat when the model said nothing', () {
    expect(draft.complete(), isFalse);
    expect(draft.chat.entries.single.id, 'prompt');
  });

  test('rejects an empty message JSON payload on the first round', () {
    draft.fullJson = '{"message":""}';

    expect(draft.complete(), isFalse);
    expect(draft.chat.entries.single.id, 'prompt');
  });

  test('keeps the text already shown when the JSON has no word', () {
    draft
      ..addSentence('Hello.')
      ..fullJson = '{"message":""}';

    expect(draft.complete(), isTrue);
    expect(draft.chat.entries.last.body, 'Hello.');
  });

  test('falls back to cleaned streamed text when JSON is truncated', () {
    draft
      ..addSentence('Hello.')
      ..fullJson = '{"text":"[scene:library] Hello.';

    expect(draft.complete(), isTrue);
    expect(draft.chat.entries.last.body, 'Hello.');
  });
}
