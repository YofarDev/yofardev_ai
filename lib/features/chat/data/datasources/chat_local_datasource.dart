import 'dart:convert';
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/models/chat.dart';
import '../../../../core/models/chat_entry.dart';
import '../../../../core/models/avatar_config.dart';
import '../../../../core/models/avatar_scene.dart';
import '../../../../core/utils/logger.dart';
import '../../../../core/services/prompt_datasource.dart';
import '../../../../core/services/settings_local_datasource.dart';

class ChatLocalDatasource {
  static const String _chatPrefix = 'chat_';
  static const String _chatMigrationKey = 'chat_title_migration_v1';

  final SettingsLocalDatasource _settingsDatasource;
  final PromptDatasource _promptDatasource;

  ChatLocalDatasource({
    required SettingsLocalDatasource settingsDatasource,
    required PromptDatasource promptDatasource,
  }) : _settingsDatasource = settingsDatasource,
       _promptDatasource = promptDatasource;

  Future<void> init() async {
    await _migrateChatDataIfNeeded();
  }

  Future<Chat> createNewChat({String? language}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String newChatId = DateTime.now().toIso8601String();
    // Use provided language or fall back to device locale
    final String chatLanguage =
        language ?? PlatformDispatcher.instance.locales.first.languageCode;
    final ChatPersona persona = await _settingsDatasource.getPersona();
    final Avatar defaultAvatar = persona.getDefaultAvatar();
    // Use the new chat pool instead of all backgrounds
    final AvatarScene randomBackground = AvatarSceneNewChatPool.getRandom();
    final Chat newChat = Chat(
      id: newChatId,
      avatar: defaultAvatar.copyWith(background: randomBackground),
      language: chatLanguage,
      systemPrompt: await _promptDatasource.getSystemPrompt(),
      persona: persona,
    );
    await _removeEmptyChats();
    await prefs.setString(
      '$_chatPrefix$newChatId',
      json.encode(newChat.toMap()),
    );
    await updateChatsList(newChatId);
    await setCurrentChatId(newChatId);
    return newChat;
  }

  /// The stored chat, or null when there is none or it cannot be read. An
  /// unreadable chat stays in storage, so it can never take the other chats
  /// down with it, and nothing is lost.
  Future<Chat?> getChat(String chatId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return _readChat(prefs, chatId);
  }

  Chat? _readChat(SharedPreferences prefs, String chatId) {
    final String? chatJson = prefs.getString('$_chatPrefix$chatId');
    if (chatJson == null) return null;
    try {
      return Chat.fromMap(json.decode(chatJson) as Map<String, dynamic>);
    } catch (e, st) {
      AppLogger.error(
        'Chat $chatId is unreadable and was skipped',
        tag: 'ChatLocalDatasource',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  /// Saves the messages of a chat; its avatar, title and the current chat are
  /// left as they are.
  Future<void> saveEntries(String chatId, List<ChatEntry> entries) =>
      _editChat(chatId, (Chat chat) => chat.copyWith(entries: entries));

  /// Saves the generated title of a chat, and nothing else.
  Future<void> saveTitle(String chatId, String title) => _editChat(
    chatId,
    (Chat chat) => chat.copyWith(title: title, titleGenerated: true),
  );

  /// Applies [edit] to the stored chat. Replies, titles and avatar changes run
  /// at the same time, so each writer changes only its own field, on a value
  /// read right before the write (no `await` in between). A deleted chat stays
  /// deleted.
  Future<void> _editChat(String chatId, Chat Function(Chat chat) edit) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Chat? chat = _readChat(prefs, chatId);
    if (chat == null) {
      AppLogger.warning(
        'Chat $chatId is not in storage: change dropped',
        tag: 'ChatLocalDatasource',
      );
      return;
    }
    await prefs.setString(
      '$_chatPrefix$chatId',
      json.encode(edit(chat).toMap()),
    );
  }

  Future<void> deleteChat(String chatId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_chatPrefix$chatId');
    final List<String> chatsList =
        prefs.getStringList('chatsList') ?? <String>[];
    if (chatsList.contains(chatId)) {
      chatsList.remove(chatId);
      await prefs.setStringList('chatsList', chatsList);
    }
  }

  Future<void> updateChatsList(String chatId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> chatsList =
        prefs.getStringList('chatsList') ?? <String>[];
    if (!chatsList.contains(chatId)) {
      chatsList.add(chatId);
      await prefs.setStringList('chatsList', chatsList);
    }
  }

  Future<List<String>> _getHistoryIds() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> chatsList =
        prefs.getStringList('chatsList') ?? <String>[];
    return chatsList;
  }

  Future<List<Chat>> getChatsList() async {
    final List<Chat> list = <Chat>[];
    final List<String> chatIds = await _getHistoryIds();
    for (final String chatId in chatIds) {
      final Chat? chat = await getChat(chatId);
      if (chat == null) continue;
      list.add(chat);
    }
    return list;
  }

  Future<Chat> getCurrentChat() async {
    final String currentChatId = await _getCurrentChatId();
    final Chat chat = await getChat(currentChatId) ?? await createNewChat();
    return chat;
  }

  Future<String> _getCurrentChatId() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String currentChat =
        prefs.getString('currentChat') ?? (await createNewChat()).id;
    return currentChat;
  }

  Future<void> setCurrentChatId(String chatId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('currentChat', chatId);
  }

  Future<void> updateAvatar(String chatId, Avatar avatar) =>
      _editChat(chatId, (Chat chat) => chat.copyWith(avatar: avatar));

  /// Drops the chats without a message. An unreadable chat is kept: it may
  /// hold messages.
  Future<void> _removeEmptyChats() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final String chatId in List<String>.of(await _getHistoryIds())) {
      final bool stored = prefs.containsKey('$_chatPrefix$chatId');
      final Chat? chat = _readChat(prefs, chatId);
      final bool unreadable = stored && chat == null;
      if (!unreadable && (chat == null || chat.entries.isEmpty)) {
        await deleteChat(chatId);
      }
    }
  }

  Future<void> _migrateChatDataIfNeeded() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool hasMigrated = prefs.getBool(_chatMigrationKey) ?? false;

      if (!hasMigrated) {
        AppLogger.info(
          'Starting chat title migration',
          tag: 'ChatLocalDatasource',
        );

        final List<Chat> chats = await getChatsList();

        // Add title/titleGenerated fields to all existing chats
        for (final Chat chat in chats) {
          final Chat migratedChat = chat.copyWith(
            title: chat.title.isNotEmpty ? chat.title : '',
            titleGenerated: chat.titleGenerated,
          );
          await prefs.setString(
            '$_chatPrefix${chat.id}',
            json.encode(migratedChat.toMap()),
          );
        }

        await prefs.setBool(_chatMigrationKey, true);
        AppLogger.info(
          'Chat title migration complete',
          tag: 'ChatLocalDatasource',
        );
      }
    } catch (e) {
      AppLogger.error(
        'Chat migration failed',
        tag: 'ChatLocalDatasource',
        error: e,
      );
    }
  }
}
