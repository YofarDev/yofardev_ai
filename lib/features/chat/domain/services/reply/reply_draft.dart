import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../../../../core/models/avatar_config.dart';
import '../../../../../core/models/chat.dart';
import '../../../../../core/models/chat_entry.dart';

/// The assistant's reply while it is being written: the last entry of [chat].
class ReplyDraft {
  ReplyDraft(Chat chat)
    : _entry = ChatEntry(
        id: const Uuid().v4(),
        entryType: EntryType.yofardev,
        body: '',
        timestamp: DateTime.now(),
      ) {
    _chat = chat.copyWith(entries: <ChatEntry>[...chat.entries, _entry]);
  }

  final ChatEntry _entry;
  final StringBuffer _text = StringBuffer();
  final StringBuffer _reasoning = StringBuffer();
  late Chat _chat;

  /// The reply's full JSON, once received. It is what gets stored.
  String? fullJson;

  Chat get chat => _chat;

  /// The sentences of the current round, as shown and spoken.
  String get text => _text.toString();

  /// Chain of thought of the current round, null when the model sent none.
  /// Thinking-mode backends require it verbatim on the assistant messages of
  /// the next request, so it is stored with the entry.
  String? get reasoning => _reasoning.isEmpty ? null : _reasoning.toString();

  /// Forgets the text of the previous request. The chat keeps showing it until
  /// the new one brings a sentence.
  void startRound() {
    _text.clear();
    _reasoning.clear();
    fullJson = null;
  }

  void addReasoning(String delta) => _reasoning.write(delta);

  void addSentence(String sentence) {
    if (_text.isNotEmpty) _text.write(' ');
    _text.write(sentence);
    _write(text);
  }

  /// Puts [entries] before the reply, which has to stay last.
  void insertBefore(List<ChatEntry> entries) {
    _chat = _chat.copyWith(
      entries: List<ChatEntry>.from(_chat.entries)
        ..insertAll(_chat.entries.length - 1, entries),
    );
  }

  /// Settles the stored text: the full JSON, or the sentences received when
  /// the provider sent none, or one that is cut or wordless. Returns false when
  /// the model said nothing in this round; what it said before a tool, if
  /// anything, stays.
  bool complete() {
    // JSON without a word (`{"message":""}`) must not be recorded as a reply
    // or erase earlier text.
    final String? json = fullJson;
    final String body = json != null && _hasWords(json) ? json : text;
    final bool silent = text.trim().isEmpty && _hasText;
    if (silent || body.trim().isEmpty) {
      dropIfEmpty();
      return false;
    }
    _write(body);
    return true;
  }

  /// Whether [raw] is a complete JSON object with a text to show, under the
  /// names a chat entry reads.
  static bool _hasWords(String raw) {
    try {
      final Object? decoded = jsonDecode(raw.trim());
      if (decoded is! Map<String, dynamic>) return false;
      final Object? value =
          decoded['text'] ??
          decoded['content'] ??
          decoded['message'] ??
          decoded['response'];
      return value is String && value.trim().isNotEmpty;
    } on FormatException {
      return false;
    }
  }

  /// Removes the reply when it holds no text. The history is replayed on every
  /// request, and some providers reject an empty assistant message (Gemini:
  /// empty text parts; DeepSeek: empty trailing assistant). The user's prompt
  /// and any tool entries stay.
  void dropIfEmpty() {
    final List<ChatEntry> entries = _chat.entries;
    if (entries.isEmpty || entries.last.id != _entry.id) return;
    if (entries.last.body.trim().isNotEmpty) return;
    _chat = _chat.copyWith(entries: entries.sublist(0, entries.length - 1));
  }

  /// Gives the chat the avatar as it is now: a tool may have changed it since
  /// the message was sent.
  void wear(Avatar Function()? currentAvatar) {
    if (currentAvatar != null) _chat = _chat.copyWith(avatar: currentAvatar());
  }

  /// Whether the reply shows something, from this round or an earlier one.
  bool get _hasText =>
      _chat.entries.last.id == _entry.id &&
      _chat.entries.last.body.trim().isNotEmpty;

  void _write(String body) {
    final List<ChatEntry> entries = List<ChatEntry>.from(_chat.entries);
    entries.last = _entry.copyWith(body: body, reasoning: reasoning);
    _chat = _chat.copyWith(entries: entries);
  }
}
