import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';

import '../services/stream_processor/json_stream_extractor.dart';
import '../utils/extensions.dart';
import '../utils/logger.dart';
import 'avatar_config.dart';

part 'chat_entry.freezed.dart';

/// Memoizes [ChatEntryExtension.getMessage] per entry instance: bubbles call
/// it on every rebuild, and the JSON decode of the same immutable body is
/// pure waste. New instances (copyWith during streaming) simply miss.
final Expando<String> _messageCache = Expando<String>();

enum EntryType { user, yofardev, functionCalling }

@freezed
sealed class ChatEntry with _$ChatEntry {
  const factory ChatEntry({
    required String id,
    required EntryType entryType,
    required String body,
    required DateTime timestamp,
    String? attachedImage,

    /// Assistant chain of thought (`reasoning_content`) captured while
    /// streaming. Thinking-mode backends require replaying it verbatim on
    /// later requests; never shown in the UI.
    String? reasoning,
  }) = _ChatEntry;
  const ChatEntry._();

  factory ChatEntry.fromJson(Map<String, dynamic> json) {
    // Handle timestamp format migration from int (milliseconds) to String (ISO8601)
    final Map<String, dynamic> processedJson = Map<String, dynamic>.from(json);
    if (processedJson['timestamp'] is int) {
      // Old format: timestamp as int (milliseconds since epoch)
      processedJson['timestamp'] = DateTime.fromMillisecondsSinceEpoch(
        processedJson['timestamp'] as int,
      ).toIso8601String();
    }
    return ChatEntry(
      id: processedJson['id'] as String,
      entryType: EnumUtils.deserialize(
        EntryType.values,
        processedJson['entryType'] as String,
      ),
      body: processedJson['body'] as String,
      timestamp: DateTime.parse(processedJson['timestamp'] as String),
      attachedImage: processedJson['attachedImage'] as String?,
      reasoning: processedJson['reasoning'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'entryType': entryType.name,
      'body': body,
      'timestamp': timestamp.toIso8601String(),
      'attachedImage': attachedImage,
      'reasoning': reasoning,
    };
  }
}

extension ChatEntryExtension on ChatEntry {
  String getMessage({bool isFromUser = false}) {
    if (isFromUser) return body.getVisiblePrompt();

    final String? cached = _messageCache[this];
    if (cached != null) {
      return cached;
    }

    final String result = _computeMessage();
    _messageCache[this] = result;
    return result;
  }

  String _computeMessage() {
    // Try to parse as JSON and extract the text/message field
    try {
      String cleanedBody = body.trim();
      final int jsonStart = cleanedBody.indexOf('{');
      final int jsonEnd = cleanedBody.lastIndexOf('}');

      // Only attempt JSON parsing if we can find a JSON object
      if (jsonStart != -1 && jsonEnd != -1 && jsonEnd > jsonStart) {
        cleanedBody = cleanedBody.substring(jsonStart, jsonEnd + 1);

        final Map<String, dynamic> map =
            json.decode(cleanedBody) as Map<String, dynamic>;

        // Support multiple field names for consistency with JsonStreamExtractor
        final String? message =
            map['text'] as String? ??
            map['content'] as String? ??
            map['message'] as String? ??
            map['response'] as String?;

        // If we found a message field in JSON, return it (even when empty, so
        // empty JSON payloads never leak raw JSON into visible history).
        if (message != null) {
          return message;
        }
      }
    } catch (e) {
      // Silently handle JSON parsing errors - the response might be plain text
      AppLogger.debug(
        'Response is not valid JSON, treating as plain text',
        tag: 'ChatEntry',
      );
    }

    // A JSON reply cut before its closing brace (token limit, lost
    // connection): show the text it got to, not the JSON.
    if (body.trimLeft().startsWith(RegExp(r'\{|```'))) {
      final String? partial = JsonStreamExtractor().extractText(body);
      if (partial != null) return partial;
    }

    // Fallback: treat the body as plain text
    return body;
  }

  AvatarConfig getAvatarConfig() {
    try {
      String body = this.body;
      if (body.isEmpty) return const AvatarConfig();

      // Try to extract valid JSON if the response contains extra text
      body = body.trim();
      final int jsonStart = body.indexOf('{');
      final int jsonEnd = body.lastIndexOf('}');

      // Only attempt JSON parsing if we can find a JSON object
      if (jsonStart != -1 && jsonEnd != -1 && jsonEnd > jsonStart) {
        body = body.substring(jsonStart, jsonEnd + 1);

        final Map<String, dynamic> map =
            jsonDecode(body) as Map<String, dynamic>;
        return AvatarConfig.fromMap(map);
      }
    } catch (e) {
      // Silently handle JSON parsing errors - the response might be plain text
      AppLogger.debug(
        'Response is not valid JSON for avatar config, using default',
        tag: 'ChatEntry',
      );
    }
    return const AvatarConfig();
  }
}
