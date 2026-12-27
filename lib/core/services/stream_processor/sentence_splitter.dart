import 'dart:math';

/// Splits text into sentences, handling incomplete final sentence
class SentenceSplitter {
  /// Sentence-ending punctuation with its closing quotes, or a colon before a
  /// line break. The text after it must have started: at the end of the
  /// buffer, "7." may still become "7.5" and "Wait." may become "Wait...".
  static final RegExp _sentenceEnd = RegExp(
    r'''[.!?]+(?:\s*»)?["'”’)*_]*(?=\s+[^\s»])|:(?=[^\S\n]*\n\s*\S)|\n(?=[^\S\n]*(?:\d{1,2}\.|[-*•])\s)''',
  );

  /// A full stop that ends a title, a shortened word or a list number.
  static final RegExp _notAnEnd = RegExp(
    r'(?:^|[\s("«])(?:M|MM|Mr|Mrs|Ms|Dr|Prof|St|vs|e\.g|i\.e|p|p\. ?ex)\.$|^\d+\.$',
  );

  /// Buffer length beyond which an unpunctuated run is force-flushed at the
  /// last soft boundary. Bounds first-audio latency when the model produces a
  /// long clause without sentence-ending punctuation.
  final int maxBufferLength;

  /// Minimum prefix length when force-flushing at a soft boundary.
  static const int _minSoftFlushLength = 60;

  String _incompleteBuffer = '';
  int _sentenceCount = 0;

  SentenceSplitter({this.maxBufferLength = 180});

  /// Extract complete sentences from text
  ///
  /// Returns list of complete sentences found
  /// Keeps incomplete sentence in buffer for next call. The last sentence of a
  /// text stays there until [flush].
  List<String> extractCompleteSentences(String text) {
    final List<String> sentences = <String>[];
    final String fullText = '$_incompleteBuffer$text';

    int start = 0;
    for (final RegExpMatch match in _sentenceEnd.allMatches(fullText)) {
      final String sentence = fullText.substring(start, match.end).trim();
      if (sentence.isEmpty || _notAnEnd.hasMatch(sentence)) continue;
      sentences.add(sentence);
      _sentenceCount++;
      start = match.end;
    }

    // Keep remainder in buffer
    _incompleteBuffer = fullText.substring(start);

    // A long unpunctuated run would delay first audio; flush it at the last
    // soft boundary (or entirely if none exists).
    while (_incompleteBuffer.length >= maxBufferLength) {
      sentences.addAll(_flushLongBuffer());
    }

    return sentences;
  }

  /// Flushes the oversized buffer at its last soft boundary (", " preferred,
  /// else any space) between [_minSoftFlushLength] and [maxBufferLength]
  /// characters in; hard-flushes the whole buffer when there is none.
  List<String> _flushLongBuffer() {
    final String buffer = _incompleteBuffer;
    _incompleteBuffer = '';

    int cutIndex = -1;
    for (
      int i = min(buffer.length - 1, maxBufferLength);
      i >= _minSoftFlushLength;
      i--
    ) {
      if (buffer[i] != ' ') continue;
      if (buffer[i - 1] == ',') {
        cutIndex = i;
        break;
      }
      if (cutIndex == -1) cutIndex = i;
    }

    final String flushedText;
    if (cutIndex != -1) {
      flushedText = buffer.substring(0, cutIndex);
      _incompleteBuffer = buffer.substring(cutIndex + 1);
    } else {
      flushedText = buffer;
    }

    final String sentence = flushedText.trim();
    if (sentence.isNotEmpty) {
      _sentenceCount++;
      return <String>[sentence];
    }
    return const <String>[];
  }

  /// Get the current incomplete buffer
  String get incompleteBuffer => _incompleteBuffer;

  /// Get total sentences extracted so far
  int get sentenceCount => _sentenceCount;

  /// Clear all state
  void clear() {
    _incompleteBuffer = '';
    _sentenceCount = 0;
  }

  /// Force flush the buffer (returns incomplete sentence as complete)
  List<String> flush() {
    final List<String> flushed = <String>[];
    if (_incompleteBuffer.trim().isNotEmpty) {
      flushed.add(_incompleteBuffer.trim());
    }
    clear();
    return flushed;
  }
}
