import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/chat_entry.dart';
import 'package:yofardev_ai/core/services/prompt_datasource.dart';
import 'package:yofardev_ai/core/services/settings_local_datasource.dart';
import 'package:yofardev_ai/features/chat/data/datasources/chat_local_datasource.dart';

class _FakePromptDatasource implements PromptDatasource {
  @override
  Future<String> getSystemPrompt() async => 'system';
}

ChatEntry _entry(String id, {EntryType type = EntryType.user}) =>
    ChatEntry(id: id, entryType: type, body: id, timestamp: DateTime(2026));

void main() {
  late ChatLocalDatasource datasource;

  /// Stores [chats] as an earlier session left them; [raw] adds chats whose
  /// stored text is given as it is.
  Future<SharedPreferences> stored(
    List<Chat> chats, {
    Map<String, String> raw = const <String, String>{},
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chatsList': <String>[
        ...raw.keys,
        for (final Chat chat in chats) chat.id,
      ],
      for (final Chat chat in chats)
        'chat_${chat.id}': json.encode(chat.toMap()),
      for (final MapEntry<String, String> e in raw.entries)
        'chat_${e.key}': e.value,
    });
    datasource = ChatLocalDatasource(
      settingsDatasource: SettingsLocalDatasource(),
      promptDatasource: _FakePromptDatasource(),
    );
    return SharedPreferences.getInstance();
  }

  group('an unreadable chat', () {
    test('does not hide the others', () async {
      await stored(
        <Chat>[
          Chat(id: 'good', entries: <ChatEntry>[_entry('hello')]),
        ],
        raw: <String, String>{'broken': '{"id": "bro'},
      );
      expect((await datasource.getChatsList()).map((Chat c) => c.id), <String>[
        'good',
      ]);
    });

    test('stays in storage when a new chat drops the empty ones', () async {
      final SharedPreferences prefs = await stored(
        <Chat>[const Chat(id: 'empty')],
        raw: <String, String>{'broken': '{"id": "bro'},
      );
      await datasource.createNewChat(language: 'en');
      expect(prefs.getString('chat_broken'), '{"id": "bro');
      expect(prefs.containsKey('chat_empty'), isFalse);
    });

    test('as the current chat gives way to a new one', () async {
      final SharedPreferences prefs = await stored(
        const <Chat>[],
        raw: <String, String>{'broken': 'null'},
      );
      await prefs.setString('currentChat', 'broken');
      final Chat chat = await datasource.getCurrentChat();
      expect(chat.id, isNot('broken'));
      expect(prefs.getString('currentChat'), chat.id);
    });
  });

  test('a persona this version does not know reads as normal', () async {
    final Map<String, dynamic> map = const Chat(id: 'a').toMap()
      ..['persona'] = 'pirate';
    await stored(const <Chat>[], raw: <String, String>{'a': json.encode(map)});
    expect((await datasource.getChat('a'))!.persona, ChatPersona.normal);
  });

  test('overlapping writes each keep their own field', () async {
    await stored(<Chat>[const Chat(id: 'a')]);
    const Avatar avatar = Avatar(hat: AvatarHat.beanie);
    await Future.wait<void>(<Future<void>>[
      datasource.saveEntries('a', <ChatEntry>[_entry('hello')]),
      datasource.updateAvatar('a', avatar),
      datasource.saveTitle('a', 'Greetings'),
    ]);

    final Chat chat = (await datasource.getChat('a'))!;
    expect(chat.entries.single.body, 'hello');
    expect(chat.avatar, avatar);
    expect(chat.title, 'Greetings');
    expect(chat.titleGenerated, isTrue);
  });

  test('a late write does not bring a deleted chat back', () async {
    final SharedPreferences prefs = await stored(<Chat>[const Chat(id: 'a')]);
    await datasource.deleteChat('a');
    await datasource.saveEntries('a', <ChatEntry>[_entry('hello')]);
    await datasource.saveTitle('a', 'Greetings');
    expect(prefs.containsKey('chat_a'), isFalse);
    expect(await datasource.getChatsList(), isEmpty);
  });

  test('saving a reply does not change which chat is current', () async {
    final SharedPreferences prefs = await stored(<Chat>[
      const Chat(id: 'a'),
      const Chat(id: 'b'),
    ]);
    await datasource.setCurrentChatId('b');
    await datasource.saveEntries('a', <ChatEntry>[_entry('late reply')]);
    expect(prefs.getString('currentChat'), 'b');
  });
}
