import 'package:freezed_annotation/freezed_annotation.dart';

part 'llm_stream_chunk.freezed.dart';
part 'llm_stream_chunk.g.dart';

/// What went wrong with a request, as far as the user can act on it.
enum LlmErrorKind {
  /// The provider refused the settings: key, model or address.
  config,

  /// The provider could not be reached, or is overloaded.
  network,

  unknown,
}

/// Represents a chunk of data from streaming LLM response
@freezed
sealed class LlmStreamChunk with _$LlmStreamChunk {
  /// A text chunk received from the stream
  const factory LlmStreamChunk.text({
    required String content,
    required bool isComplete,
  }) = _LlmStreamChunkText;

  /// An error occurred during streaming
  const factory LlmStreamChunk.error(
    String message, {
    @Default(LlmErrorKind.unknown) LlmErrorKind kind,
  }) = _LlmStreamChunkError;

  /// A fragment of a thinking model's chain of thought
  /// (`delta.reasoning_content`, DeepSeek-style). Carries no speakable
  /// content: callers accumulate it so it can be replayed verbatim on the
  /// next request, which thinking-mode backends require.
  const factory LlmStreamChunk.reasoning({required String content}) =
      _LlmStreamChunkReasoning;

  /// A fragment of a streamed tool call (OpenAI `delta.tool_calls`).
  ///
  /// `arguments` arrives fragmented across chunks and must be concatenated
  /// per [index]; `id`/`name` usually arrive once on the first fragment.
  const factory LlmStreamChunk.toolCallDelta({
    required int index,
    String? id,
    String? name,
    String? argumentsDelta,
  }) = _LlmStreamChunkToolCallDelta;

  /// Stream completed successfully
  const factory LlmStreamChunk.complete() = _LlmStreamChunkComplete;

  factory LlmStreamChunk.fromJson(Map<String, dynamic> json) =>
      _$LlmStreamChunkFromJson(json);
}
