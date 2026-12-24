import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';

void main() {
  String shown(String body, {required bool isFromUser}) => ChatEntry(
    id: 'e',
    entryType: isFromUser ? EntryType.user : EntryType.yofardev,
    body: body,
    timestamp: DateTime(2026),
  ).getMessage(isFromUser: isFromUser);

  test('a prompt keeps the quotes and JSON the user typed', () {
    for (final String prompt in <String>[
      "print('''hello''') please",
      'why is {"message": "x"} invalid?',
      "it's fine",
    ]) {
      expect(
        shown(
          "Date : today\nAvatar Config :\n{\n...\n}\nUser : \n'''$prompt'''",
          isFromUser: true,
        ),
        prompt,
      );
    }
  });

  test('a reply keeps its triple quotes', () {
    expect(
      shown(
        '{"message": "Use \'\'\'text\'\'\' in Python."}',
        isFromUser: false,
      ),
      "Use '''text''' in Python.",
    );
  });

  test('a reply cut before its end shows its text, not JSON', () {
    expect(
      shown('{"message": "Once upon a ti', isFromUser: false),
      'Once upon a ti',
    );
  });

  test('a plain-text reply is shown as is', () {
    expect(shown('Hello there.', isFromUser: false), 'Hello there.');
  });
}
