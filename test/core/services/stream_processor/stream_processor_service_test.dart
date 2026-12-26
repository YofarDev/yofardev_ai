import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/llm/llm_stream_chunk.dart';
import 'package:yofardev_ai/core/services/stream_processor/sentence_chunk.dart';
import 'package:yofardev_ai/core/services/stream_processor/stream_processor_service.dart';

void main() {
  group('StreamProcessorService', () {
    late StreamProcessorService processor;

    setUp(() {
      processor = StreamProcessorService();
    });

    test('JSON structure and avatar metadata never reach speech', () async {
      const List<String> pieces = <String>[
        '```json\n{',
        '"mes',
        'sage":',
        ' "Hello.',
        ' How are you?',
        '"',
        ', "mood": "happy",',
        ' "background": "beach"}',
        '\n```',
      ];
      final List<SentenceChunk> results = await processor
          .processStream(
            Stream<LlmStreamChunk>.fromIterable(<LlmStreamChunk>[
              for (final String piece in pieces)
                LlmStreamChunk.text(content: piece, isComplete: false),
              const LlmStreamChunk.complete(),
            ]),
          )
          .toList();
      final List<String> spoken = <String>[];
      for (final SentenceChunk result in results) {
        result.when(
          sentence: (String text, int _) => spoken.add(text),
          metadata: (_) {},
          complete: () {},
          error: (_, _) {},
        );
      }
      expect(spoken, <String>['Hello.', 'How are you?']);
    });

    test('reasoning chunks carry no speakable content', () async {
      final Stream<LlmStreamChunk> chunks =
          Stream<LlmStreamChunk>.fromIterable(<LlmStreamChunk>[
            const LlmStreamChunk.reasoning(content: 'let me think about it'),
            const LlmStreamChunk.text(content: 'Hello!', isComplete: true),
          ]);

      final List<SentenceChunk> results = await processor
          .processStream(chunks, expectJson: false)
          .toList();

      final List<SentenceChunk> sentences = results
          .where(
            (SentenceChunk r) =>
                r.maybeWhen(sentence: (_, _) => true, orElse: () => false),
          )
          .toList();
      expect(sentences.length, 1);
      expect(
        sentences.first.maybeWhen(
          sentence: (String text, _) => text,
          orElse: () => '',
        ),
        'Hello!',
      );
    });

    test('should extract complete sentences from text chunks', () async {
      final Stream<LlmStreamChunk> chunks =
          Stream<LlmStreamChunk>.fromIterable(<LlmStreamChunk>[
            const LlmStreamChunk.text(
              content: 'Hello world. How are you? ',
              isComplete: false,
            ),
            const LlmStreamChunk.text(content: 'I am fine!', isComplete: true),
          ]);

      final List<SentenceChunk> results = await processor
          .processStream(chunks, expectJson: false)
          .toList();

      final List<SentenceChunk> sentences = results
          .where(
            (SentenceChunk r) =>
                r.maybeWhen(sentence: (_, _) => true, orElse: () => false),
          )
          .toList();

      expect(sentences.length, greaterThanOrEqualTo(1));
      final SentenceChunk firstSentence = sentences.first;
      final String sentenceText = firstSentence.maybeWhen(
        sentence: (String text, _) => text,
        orElse: () => '',
      );
      expect(sentenceText, contains('Hello world'));
    });

    test('should handle JSON streaming', () async {
      final Stream<LlmStreamChunk> chunks =
          Stream<LlmStreamChunk>.fromIterable(<LlmStreamChunk>[
            const LlmStreamChunk.text(
              content: '{"text": "Hello',
              isComplete: false,
            ),
            const LlmStreamChunk.text(
              content: ' world. How are',
              isComplete: false,
            ),
            const LlmStreamChunk.text(content: ' you?"}', isComplete: true),
          ]);

      final List<SentenceChunk> results = await processor
          .processStream(chunks)
          .toList();

      final List<SentenceChunk> sentences = results
          .where(
            (SentenceChunk r) =>
                r.maybeWhen(sentence: (_, _) => true, orElse: () => false),
          )
          .toList();

      expect(sentences.length, greaterThan(0));
      final SentenceChunk firstSentence = sentences.first;
      final String sentenceText = firstSentence.maybeWhen(
        sentence: (String text, _) => text,
        orElse: () => '',
      );
      expect(sentenceText, contains('Hello world'));
    });

    test('should emit complete at end of stream', () async {
      final Stream<LlmStreamChunk> chunks = Stream<LlmStreamChunk>.fromIterable(
        <LlmStreamChunk>[
          const LlmStreamChunk.text(content: 'Test.', isComplete: true),
        ],
      );

      final List<SentenceChunk> results = await processor
          .processStream(chunks, expectJson: false)
          .toList();

      expect(
        results.any(
          (SentenceChunk r) =>
              r.maybeWhen(complete: () => true, orElse: () => false),
        ),
        isTrue,
      );
    });

    test('should emit sentences before full JSON completion', () async {
      final StreamController<LlmStreamChunk> chunksController =
          StreamController<LlmStreamChunk>();
      final List<SentenceChunk> emittedChunks = <SentenceChunk>[];

      final Future<void> done = processor
          .processStream(chunksController.stream)
          .forEach(emittedChunks.add);

      chunksController.add(
        const LlmStreamChunk.text(
          content: '{"text":"Hello there. How',
          isComplete: false,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      int sentenceCount = emittedChunks.where((SentenceChunk chunk) {
        return chunk.maybeWhen(
          sentence: (String _, int _) => true,
          orElse: () => false,
        );
      }).length;
      expect(sentenceCount, 1);

      chunksController.add(
        const LlmStreamChunk.text(content: ' are you', isComplete: false),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      sentenceCount = emittedChunks.where((SentenceChunk chunk) {
        return chunk.maybeWhen(
          sentence: (String _, int _) => true,
          orElse: () => false,
        );
      }).length;
      expect(sentenceCount, 1);

      chunksController.add(
        const LlmStreamChunk.text(content: '?"}', isComplete: true),
      );
      await chunksController.close();
      await done;

      sentenceCount = emittedChunks.where((SentenceChunk chunk) {
        return chunk.maybeWhen(
          sentence: (String _, int _) => true,
          orElse: () => false,
        );
      }).length;
      expect(sentenceCount, 2);
    });

    test('the last sentence does not wait for the fields after it', () async {
      final StreamController<LlmStreamChunk> llm =
          StreamController<LlmStreamChunk>();
      final List<String> spoken = <String>[];
      final Future<void> done = processor
          .processStream(llm.stream)
          .forEach(
            (SentenceChunk chunk) => chunk.maybeWhen(
              sentence: (String text, int _) => spoken.add(text),
              orElse: () {
                return null;
              },
            ),
          );

      llm.add(
        const LlmStreamChunk.text(
          content: '{"message":"It is 7.5 degrees.", "mood',
          isComplete: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(spoken, <String>['It is 7.5 degrees.']);

      llm.add(
        const LlmStreamChunk.text(content: '":"happy"}', isComplete: true),
      );
      await llm.close();
      await done;
      expect(spoken, <String>['It is 7.5 degrees.']);
    });

    test('concurrent streams do not share sentence buffers', () async {
      final StreamController<LlmStreamChunk> controllerA =
          StreamController<LlmStreamChunk>();
      final StreamController<LlmStreamChunk> controllerB =
          StreamController<LlmStreamChunk>();

      final Stream<SentenceChunk> streamA = processor.processStream(
        controllerA.stream,
        expectJson: false,
      );
      final Stream<SentenceChunk> streamB = processor.processStream(
        controllerB.stream,
        expectJson: false,
      );

      final List<String> sentencesA = <String>[];
      final List<String> sentencesB = <String>[];
      final StreamSubscription<SentenceChunk> subA = streamA.listen(
        (SentenceChunk c) => c.when(
          sentence: (String t, int _) => sentencesA.add(t),
          metadata: (_) => null,
          complete: () => null,
          error: (_, _) => null,
        ),
      );
      final StreamSubscription<SentenceChunk> subB = streamB.listen(
        (SentenceChunk c) => c.when(
          sentence: (String t, int _) => sentencesB.add(t),
          metadata: (_) => null,
          complete: () => null,
          error: (_, _) => null,
        ),
      );

      // A ends with an incomplete fragment (no isComplete: true and no
      // complete chunk), so pre-fix it stays buffered in the SHARED splitter
      // and B's completion flush drains it into B's stream.
      controllerA.add(
        const LlmStreamChunk.text(
          content: 'From A. unfinished tail',
          isComplete: false,
        ),
      );
      controllerB.add(
        const LlmStreamChunk.text(content: 'From B. ', isComplete: true),
      );
      await Future<void>.delayed(Duration.zero);
      await controllerA.close();
      await controllerB.close();
      await Future<void>.delayed(Duration.zero);
      await subA.cancel();
      await subB.cancel();

      // Load-bearing: pre-fix, B's flush drains A's leftover into B's list.
      expect(sentencesB, <String>['From B.']);
    });

    group('the reply ends exactly once', () {
      Future<List<String>> run(List<LlmStreamChunk> chunks) async => <String>[
        await for (final SentenceChunk result in processor.processStream(
          Stream<LlmStreamChunk>.fromIterable(chunks),
        ))
          result.when(
            sentence: (String text, int _) => text,
            metadata: (Map<String, dynamic> json) => 'json:${json['fullJson']}',
            complete: () => 'end',
            error: (String message, LlmErrorKind kind) => 'error:${kind.name}',
          ),
      ];

      test('when both the last text and the stream announce it', () async {
        expect(
          await run(const <LlmStreamChunk>[
            LlmStreamChunk.text(
              content: '{"message": "Hi."}',
              isComplete: true,
            ),
            LlmStreamChunk.complete(),
          ]),
          <String>['Hi.', 'json:{"message": "Hi."}', 'end'],
        );
      });

      test('at the last chunk when several of them announce it', () async {
        expect(
          await run(const <LlmStreamChunk>[
            LlmStreamChunk.text(content: '{"message": "Hi. ', isComplete: true),
            LlmStreamChunk.text(content: 'How are you"}', isComplete: true),
            LlmStreamChunk.complete(),
          ]),
          <String>[
            'Hi.',
            'How are you',
            'json:{"message": "Hi. How are you"}',
            'end',
          ],
        );
      });

      test('when the stream just closes', () async {
        expect(
          await run(const <LlmStreamChunk>[
            LlmStreamChunk.text(content: '{"message": "Hi', isComplete: false),
          ]),
          <String>['Hi', 'json:{"message": "Hi', 'end'],
        );
      });

      test('never after an error, which keeps its kind', () async {
        expect(
          await run(const <LlmStreamChunk>[
            LlmStreamChunk.text(content: '{"message": "Hi', isComplete: false),
            LlmStreamChunk.error('down', kind: LlmErrorKind.network),
          ]),
          <String>['error:network'],
        );
      });
    });

    group('a reply to a JSON request', () {
      Future<List<String>> spoken(String raw) async => <String>[
        await for (final SentenceChunk result in processor.processStream(
          Stream<LlmStreamChunk>.fromIterable(<LlmStreamChunk>[
            LlmStreamChunk.text(content: raw, isComplete: false),
            const LlmStreamChunk.complete(),
          ]),
        ))
          ...result.maybeWhen(
            sentence: (String text, int _) => <String>[text],
            orElse: () => const <String>[],
          ),
      ];

      test('in plain text is spoken, braces included', () async {
        expect(await spoken('Write {name} here. Done'), <String>[
          'Write {name} here.',
          'Done',
        ]);
      });

      test('in JSON without a reply field is never read out', () async {
        for (final String raw in <String>[
          '{"mood": "happy"}',
          '{',
          '```json\n{',
          'Here you go: {"mo',
        ]) {
          expect(await spoken(raw), isEmpty, reason: raw);
        }
      });
    });

    test('a plain-text reply to a JSON request is spoken', () async {
      final List<SentenceChunk> results = await processor
          .processStream(
            Stream<LlmStreamChunk>.fromIterable(const <LlmStreamChunk>[
              LlmStreamChunk.text(
                content: 'Hello there. How',
                isComplete: false,
              ),
              LlmStreamChunk.text(content: ' are you?', isComplete: false),
              LlmStreamChunk.complete(),
            ]),
          )
          .toList();
      expect(
        <String>[
          for (final SentenceChunk result in results)
            ?result.maybeWhen(
              sentence: (String text, int _) => text,
              orElse: () => null,
            ),
        ],
        <String>['Hello there.', 'How are you?'],
      );
    });
  });
}
