import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/stream_processor/sentence_splitter.dart';

void main() {
  group('SentenceSplitter', () {
    group('normal behavior (default maxBufferLength)', () {
      test('splits on sentence-ending punctuation', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final List<String> sentences = splitter.extractCompleteSentences(
          'Hello there! How are you? Fine.',
        );
        expect(sentences, <String>['Hello there!', 'How are you?']);
        // Nothing says yet that "Fine." is over ("Fine..." may follow).
        expect(splitter.flush(), <String>['Fine.']);
        expect(splitter.incompleteBuffer, isEmpty);
      });

      test('keeps incomplete text in the buffer', () {
        final SentenceSplitter splitter = SentenceSplitter();
        expect(
          splitter.extractCompleteSentences('Hello there! How are'),
          <String>['Hello there!'],
        );
        expect(splitter.incompleteBuffer, ' How are');
      });

      test('ordinary sentences under the cap are unaffected', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final String text =
            "This is a perfectly ordinary sentence that flows along "
            "without any interruption and stays comfortably under the "
            "buffer cap. And here follows a second one.";
        final List<String> sentences = splitter.extractCompleteSentences(text);
        expect(<String>[...sentences, ...splitter.flush()], hasLength(2));
      });

      const Map<String, List<String>> cases = <String, List<String>>{
        'It is 7.5 degrees. Cold!': <String>['It is 7.5 degrees.', 'Cold!'],
        'Wait... really?! Yes.': <String>['Wait...', 'really?!', 'Yes.'],
        'See example.com now.': <String>['See example.com now.'],
        'M. Dupont arrive. Il rit.': <String>['M. Dupont arrive.', 'Il rit.'],
        'He said "Go." Then left.': <String>['He said "Go."', 'Then left.'],
        '« Bonjour ! » dit-il. Bien.': <String>[
          '« Bonjour ! »',
          'dit-il.',
          'Bien.',
        ],
        '1. Cut it. 2. Eat it.': <String>['1. Cut it.', '2. Eat it.'],
        'List:\n1. One\n2. Two': <String>['List:', '1. One', '2. Two'],
        'List:\n\n1. One.\n\n2. Two.': <String>['List:', '1. One.', '2. Two.'],
        '- Apples\n- Pears\nDone.': <String>['- Apples', '- Pears\nDone.'],
        'He was born in\n2019. Then he left.': <String>[
          'He was born in\n2019.',
          'Then he left.',
        ],
        'Prends un fruit, p. ex. une pomme.': <String>[
          'Prends un fruit, p. ex. une pomme.',
        ],
      };
      cases.forEach((String text, List<String> expected) {
        test('cuts "$text", whole or one character at a time', () {
          final SentenceSplitter whole = SentenceSplitter();
          expect(<String>[
            ...whole.extractCompleteSentences(text),
            ...whole.flush(),
          ], expected);

          final SentenceSplitter streamed = SentenceSplitter();
          expect(<String>[
            for (final String char in text.split(''))
              ...streamed.extractCompleteSentences(char),
            ...streamed.flush(),
          ], expected);
        });
      });
    });

    group('max-length flush', () {
      test('a 400-char unpunctuated run is flushed in bounded chunks', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final String longRun = List<String>.generate(
          80,
          (int i) => 'word$i',
        ).join(' ');
        expect(longRun.length, greaterThan(400));

        final List<String> chunks = <String>[];
        // Simulate streaming: small deltas, as SSE chunks arrive.
        for (int i = 0; i < longRun.length; i += 20) {
          chunks.addAll(
            splitter.extractCompleteSentences(
              longRun.substring(i, (i + 20).clamp(0, longRun.length)),
            ),
          );
        }

        expect(chunks, isNotEmpty);
        for (final String chunk in chunks) {
          expect(
            chunk.length,
            lessThanOrEqualTo(180 + 1), // flush cap plus slack
            reason: 'chunk too long: ${chunk.length}',
          );
        }
        // No content lost: emitted text plus whatever remains buffered.
        final String emitted = chunks.join(' ');
        expect(
          emitted.length + splitter.incompleteBuffer.trim().length,
          greaterThanOrEqualTo(longRun.length - 20),
        );
      });

      test('without a comma, cuts at the last space under the cap', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final List<String> chunks = splitter.extractCompleteSentences(
          'word ' * 40,
        );
        expect(chunks, <String>[('word ' * 36).trim()]);
      });

      test('flushes at the last comma boundary', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final String prefix = 'w' * 70;
        final String longRun =
            '$prefix, and here comes a long tail without any period '
            '${'x' * 120}';
        final List<String> chunks = splitter.extractCompleteSentences(longRun);

        expect(chunks, hasLength(1));
        expect(chunks.first, startsWith(prefix));
        // Remainder stays buffered for the next call; only the boundary
        // space is consumed.
        expect(splitter.incompleteBuffer, isNotEmpty);
        expect(
          chunks.first.length + 1 + splitter.incompleteBuffer.length,
          longRun.length,
        );
      });

      test('hard-flushes when no soft boundary exists', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final List<String> chunks = splitter.extractCompleteSentences(
          'b' * 200,
        );
        expect(chunks, <String>['b' * 200]);
        expect(splitter.incompleteBuffer, isEmpty);
      });

      test('a custom smaller maxBufferLength is honored', () {
        final SentenceSplitter splitter = SentenceSplitter(maxBufferLength: 50);
        final List<String> chunks = splitter.extractCompleteSentences(
          'c' * 120,
        );
        expect(chunks, hasLength(1));
        expect(chunks.first, 'c' * 120);
      });

      test('streaming across multiple calls keeps flushing', () {
        final SentenceSplitter splitter = SentenceSplitter();
        final List<String> all = <String>[];
        for (int i = 0; i < 20; i++) {
          all.addAll(splitter.extractCompleteSentences('word ' * 4));
        }
        // No punctuation anywhere, yet chunks are emitted instead of growing.
        expect(all, isNotEmpty);
        for (final String chunk in all) {
          expect(chunk.length, lessThanOrEqualTo(180 + 1));
        }
      });
    });
  });
}
