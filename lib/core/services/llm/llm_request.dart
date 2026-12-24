import '../../models/llm_config.dart';

/// What every request to an OpenAI-compatible provider shares, streamed or
/// not: where it goes, who sends it, and how long it may stay silent.
extension LlmRequest on LlmConfig {
  /// The chat endpoint. The base URL is typed by hand: a trailing slash or a
  /// pasted space must not break it.
  Uri get chatCompletionsUri => Uri.parse(
    '${baseUrl.trim().replaceFirst(RegExp(r'/+$'), '')}/chat/completions',
  );

  Map<String, String> get requestHeaders => <String, String>{
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${apiKey.trim()}',
  };

  /// The `response_format` for a JSON reply, or null when this provider must
  /// not be sent one (the prompt still asks for JSON). The app has no schema
  /// to send, so `jsonSchema` asks for a plain JSON object.
  Map<String, String>? get jsonResponseFormat => switch (responseFormatType) {
    ResponseFormatType.jsonObject ||
    ResponseFormatType.jsonSchema => <String, String>{'type': 'json_object'},
    ResponseFormatType.none || ResponseFormatType.text => null,
  };
}

/// The longest silence accepted from a provider: before its first byte, and
/// between two of them. Generous on purpose (a local model loads, a thinking
/// model thinks); the user can stop a reply at any time.
const Duration llmSilenceLimit = Duration(minutes: 2);
