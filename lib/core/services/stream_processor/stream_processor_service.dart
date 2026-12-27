import 'dart:async';
import '../../utils/logger.dart';
import '../llm/llm_stream_chunk.dart';
import 'json_stream_extractor.dart';
import 'sentence_chunk.dart';
import 'sentence_splitter.dart';

/// Processes streaming LLM chunks and emits sentence chunks for TTS
class StreamProcessorService {
  /// Process streaming LLM chunks and emit sentence chunks
  ///
  /// Returns a Stream of SentenceChunk ready for TTS generation. The reply
  /// ends exactly once, on [LlmStreamChunk.complete] or when the stream just
  /// closes; after an error it does not end at all. The `isComplete` of a
  /// text chunk does not end it: some providers set it on several chunks.
  Stream<SentenceChunk> processStream(
    Stream<LlmStreamChunk> llmChunks, {
    bool expectJson = true,
  }) async* {
    // Fresh per call: the service is a singleton but a reply is stateful, so
    // two overlapping streams must never share buffers.
    final _Reply reply = _Reply(expectJson: expectJson);

    await for (final LlmStreamChunk chunk in llmChunks) {
      final List<SentenceChunk> results = chunk.when(
        text: (String content, bool _) => reply.add(content),
        error: (String message, LlmErrorKind kind) {
          AppLogger.error(
            'Stream error (kind=${kind.name}, messageLength=${message.length})',
            tag: 'StreamProcessor',
          );
          reply.abandon();
          return <SentenceChunk>[SentenceChunk.error(message, kind: kind)];
        },
        // Chain-of-thought and tool-call fragments are never spoken; the
        // caller taps the raw stream to accumulate them.
        reasoning: (String content) => const <SentenceChunk>[],
        toolCallDelta:
            (int index, String? id, String? name, String? argumentsDelta) =>
                const <SentenceChunk>[],
        complete: reply.finish,
      );
      for (final SentenceChunk result in results) {
        yield result;
      }
    }

    for (final SentenceChunk result in reply.finish()) {
      yield result;
    }
  }
}

/// One reply on its way from raw text to sentences.
class _Reply {
  _Reply({required this.expectJson});

  final bool expectJson;
  final JsonStreamExtractor _extractor = JsonStreamExtractor();
  final SentenceSplitter _splitter = SentenceSplitter();
  int _sentenceIndex = 0;
  bool _finished = false;

  /// Whether the JSON reply field gave something to say.
  bool _hasSpeech = false;

  /// The sentences [content] completes. In JSON mode, text outside the reply
  /// field (punctuation, metadata, a partial key) is not speakable.
  List<SentenceChunk> add(String content) {
    final String? speech = _extractor.extractText(
      content,
      expectJson: expectJson,
    );
    if (speech != null) _hasSpeech = true;
    return _sentences(<String>[
      ..._splitter.extractCompleteSentences(speech ?? ''),
      // The last sentence does not wait for the fields after the reply text.
      if (_extractor.isTextComplete) ..._splitter.flush(),
    ]);
  }

  /// The rest of the reply, once: later calls return nothing.
  List<SentenceChunk> finish() {
    if (_finished) return const <SentenceChunk>[];
    _finished = true;

    final String raw = _extractor.getRawContent();
    // A model that ignored the JSON instruction answered in plain text: that
    // text is the reply.
    final bool plainText = expectJson && !_hasSpeech && isPlainTextReply(raw);
    return <SentenceChunk>[
      if (plainText) ..._sentences(_splitter.extractCompleteSentences(raw)),
      ..._sentences(_splitter.flush()),
      if (expectJson && raw.trim().isNotEmpty)
        SentenceChunk.metadata(json: <String, dynamic>{'fullJson': raw}),
      const SentenceChunk.complete(),
    ];
  }

  void abandon() => _finished = true;

  List<SentenceChunk> _sentences(List<String> sentences) => <SentenceChunk>[
    for (final String sentence in sentences)
      if (sentence.trim().isNotEmpty)
        SentenceChunk.sentence(text: sentence, index: _sentenceIndex++),
  ];
}
