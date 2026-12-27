import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../utils/logger.dart';
import '../../models/llm_config.dart';
import '../../models/llm_message.dart';
import 'llm_config_manager.dart';
import 'llm_request.dart';
import 'llm_stream_chunk.dart';
import 'llm_usage_logger.dart';

/// Implementation of LLM streaming service
///
/// Handles streaming requests to LLM APIs using Server-Sent Events (SSE).
/// This service focuses solely on streaming logic, separate from
/// configuration management.
class LlmStreamingService {
  LlmStreamingService({
    required http.Client client,
    required LlmConfigManager configManager,
  }) : _client = client,
       _configManager = configManager;

  final http.Client _client;
  final LlmConfigManager _configManager;

  Stream<LlmStreamChunk> promptModelStream({
    required List<LlmMessage> messages,
    required String systemPrompt,
    LlmConfig? config,
    bool returnJson = false,
    bool debugLogs = false,
    List<Map<String, dynamic>>? tools,
    bool allowToolCalls = true,
  }) async* {
    final LlmConfig? activeConfig = config ?? _configManager.getCurrentConfig();
    if (activeConfig == null) {
      yield const LlmStreamChunk.error(
        'No LLM Configuration selected.',
        kind: LlmErrorKind.config,
      );
      return;
    }

    final List<Map<String, dynamic>> apiMessages = await _buildApiMessages(
      messages,
      systemPrompt,
    );

    final Map<String, dynamic> body = <String, dynamic>{
      'model': activeConfig.model.trim(),
      'messages': apiMessages,
      'temperature': activeConfig.temperature,
      'stream': true, // Enable streaming
      // Ask OpenAI-compatible providers to send a final usage event so
      // prompt-cache hits are observable. Providers without support are
      // expected to ignore the field.
      'stream_options': <String, bool>{'include_usage': true},
    };

    final Map<String, String>? responseFormat = activeConfig.jsonResponseFormat;
    if (returnJson && responseFormat != null) {
      body['response_format'] = responseFormat;
    }

    if (tools != null && tools.isNotEmpty) {
      body['tools'] = tools;
      body['tool_choice'] = allowToolCalls ? 'auto' : 'none';
    }

    if (debugLogs) {
      AppLogger.debug(
        'Starting stream request to ${activeConfig.baseUrl}/chat/completions',
        tag: 'LlmStreamingService',
      );
    }

    AppLogger.info(
      'LLM stream started: model=${activeConfig.model.trim()}, messages=${apiMessages.length}',
      tag: 'LlmStreamingService',
    );

    try {
      final http.StreamedResponse response = await _client
          .send(
            http.Request('POST', activeConfig.chatCompletionsUri)
              ..headers.addAll(activeConfig.requestHeaders)
              ..body = json.encode(body),
          )
          .timeout(llmSilenceLimit);
      final Stream<List<int>> bytes = response.stream.timeout(llmSilenceLimit);

      if (response.statusCode != 200) {
        final String errorBody = await utf8.decodeStream(bytes);
        AppLogger.error(
          'Stream API Error: HTTP ${response.statusCode} (bodyLength=${errorBody.length})',
          tag: 'LlmStreamingService',
        );
        yield LlmStreamChunk.error(
          'HTTP ${response.statusCode}: $errorBody',
          kind: _kindOfStatus(response.statusCode),
        );
        return;
      }

      // Parse SSE (Server-Sent Events) stream
      await for (final String line
          in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
        // The space after the colon is optional in the SSE format.
        if (!line.startsWith('data:')) continue;
        final String data = line.substring(5).trim();
        if (data == '[DONE]') break;

        try {
          final Map<String, dynamic> jsonData =
              json.decode(data) as Map<String, dynamic>;

          // The final usage event carries token counts (OpenAI) or cache-hit
          // stats (DeepSeek) and may have an empty choices list.
          final Map<String, dynamic>? usage =
              jsonData['usage'] as Map<String, dynamic>?;
          if (usage != null) {
            logTokenUsage(usage);
          }

          // A provider that fails after its 200 says so inside the stream.
          final Object? error = jsonData['error'];
          if (error != null) {
            AppLogger.error(
              'Error inside the stream (${error.runtimeType})',
              tag: 'LlmStreamingService',
            );
            yield LlmStreamChunk.error('Provider error: $error');
            return;
          }

          final List<dynamic>? choices = jsonData['choices'] as List<dynamic>?;
          if (choices == null || choices.isEmpty) continue;

          final Map<String, dynamic> choice =
              choices[0] as Map<String, dynamic>;
          final Map<String, dynamic>? delta =
              choice['delta'] as Map<String, dynamic>?;

          // Streamed tool calls arrive as fragmented deltas keyed by index.
          final List<dynamic>? toolCallDeltas =
              delta?['tool_calls'] as List<dynamic>?;
          for (final dynamic tc in toolCallDeltas ?? const <dynamic>[]) {
            final Map<String, dynamic> tcMap = tc as Map<String, dynamic>;
            final Map<String, dynamic>? function =
                tcMap['function'] as Map<String, dynamic>?;
            yield LlmStreamChunk.toolCallDelta(
              index: (tcMap['index'] as num?)?.toInt() ?? 0,
              id: tcMap['id'] as String?,
              name: function?['name'] as String?,
              argumentsDelta: function?['arguments'] as String?,
            );
          }

          final String? reasoning = delta?['reasoning_content'] as String?;
          if (reasoning != null && reasoning.isNotEmpty) {
            yield LlmStreamChunk.reasoning(content: reasoning);
          }

          final String? finishReason = choice['finish_reason'] as String?;
          if (finishReason == 'length') {
            AppLogger.warning(
              'Reply cut by the token limit of the model',
              tag: 'LlmStreamingService',
            );
          }

          final String? content = delta?['content'] as String?;
          if (content != null && content.isNotEmpty) {
            yield LlmStreamChunk.text(
              content: content,
              isComplete: finishReason == 'stop',
            );
          }
        } catch (e) {
          AppLogger.warning(
            'Failed to parse stream chunk (${e.runtimeType}, length=${line.length})',
            tag: 'LlmStreamingService',
          );
        }
      }

      // Not every provider ends with [DONE]: the end of the stream is the end
      // of the reply.
      yield const LlmStreamChunk.complete();
      AppLogger.info('LLM stream completed', tag: 'LlmStreamingService');
    } catch (e) {
      AppLogger.error(
        'Exception in streaming request',
        tag: 'LlmStreamingService',
        error: e,
      );
      yield LlmStreamChunk.error('Stream error: $e', kind: _kindOf(e));
    }
  }
}

LlmErrorKind _kindOfStatus(int statusCode) => switch (statusCode) {
  401 || 403 || 404 => LlmErrorKind.config,
  408 || 429 || >= 500 => LlmErrorKind.network,
  _ => LlmErrorKind.unknown,
};

LlmErrorKind _kindOf(Object error) => switch (error) {
  TimeoutException() ||
  IOException() ||
  http.ClientException() => LlmErrorKind.network,
  // The address of the provider is not a URL.
  FormatException() || ArgumentError() => LlmErrorKind.config,
  _ => LlmErrorKind.unknown,
};

/// Builds the OpenAI message array. A user message carrying an image path
/// becomes a two-part content array (text + data-URL image); everything
/// else maps via [LlmMessage.toMap].
Future<List<Map<String, dynamic>>> _buildApiMessages(
  List<LlmMessage> messages,
  String systemPrompt,
) async {
  final List<Map<String, dynamic>> apiMessages = <Map<String, dynamic>>[
    <String, dynamic>{'role': 'system', 'content': systemPrompt},
  ];
  for (final LlmMessage m in messages) {
    final String? dataUrl = m.role == LlmMessageRole.user
        ? await _imageDataUrl(m.attachedFile)
        : null;
    if (dataUrl != null) {
      apiMessages.add(<String, dynamic>{
        'role': 'user',
        'content': <Map<String, dynamic>>[
          <String, dynamic>{'type': 'text', 'text': m.body},
          <String, dynamic>{
            'type': 'image_url',
            'image_url': <String, dynamic>{'url': dataUrl},
          },
        ],
      });
      continue;
    }
    apiMessages.add(m.toMap());
  }
  return apiMessages;
}

/// Reads the image at [path] into a base64 data URL, or null when absent,
/// unreadable, or on web (file IO unsupported there).
Future<String?> _imageDataUrl(String? path) async {
  if (path == null || kIsWeb) {
    return null;
  }
  try {
    final File file = File(path);
    if (!await file.exists()) {
      AppLogger.debug('Attached image not found: $path', tag: 'LlmStreaming');
      return null;
    }
    final Uint8List bytes = await file.readAsBytes();
    final String ext = path.split('.').last.toLowerCase();
    final String mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };
    return 'data:$mime;base64,${base64Encode(bytes)}';
  } catch (e) {
    AppLogger.error(
      'Failed to read attached image',
      tag: 'LlmStreaming',
      error: e,
    );
    return null;
  }
}
