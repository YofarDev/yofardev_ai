import '../models/avatar_config.dart';
import '../models/chat.dart';
import '../models/chat_entry.dart';
import '../models/result.dart';

/// Stays in core: consumed by the demo feature (and chat itself); features
/// may not import another feature's internals, and chat → demo must stay
/// acyclic (demo may not depend on chat's barrel).
abstract class ChatRepository {
  Future<Result<Chat>> createNewChat({String? language});
  Future<Result<Chat?>> getChat(String id);
  Future<Result<List<Chat>>> getChatsList();

  /// Each writer saves its own field only: a reply, a title and an avatar
  /// change can finish in any order without undoing each other. They do
  /// nothing when the chat was deleted meanwhile.
  Future<Result<void>> saveEntries(String chatId, List<ChatEntry> entries);
  Future<Result<void>> saveTitle(String chatId, String title);
  Future<Result<void>> updateAvatar(String chatId, Avatar avatar);

  Future<Result<void>> deleteChat(String id);
  Future<Result<void>> setCurrentChatId(String id);
  Future<Result<Chat>> getCurrentChat();
}
