import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/avatar_cue.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/audio/voice_effects_service.dart';
import 'package:yofardev_ai/features/sound/domain/services/tts_synthesizer.dart';
import 'package:yofardev_ai/features/sound/domain/services/tts_queue_service.dart';
import 'package:yofardev_ai/features/sound/domain/tts_queue_item.dart';

class MockTtsDatasource extends Mock implements TtsSynthesizer {}

class MockVoiceEffectsService extends Mock implements VoiceEffectsService {}

void main() {
  // Register fallback value for VoiceEffect
  setUpAll(() {
    registerFallbackValue(VoiceEffect.none);
  });

  group('TtsQueueService', () {
    late TtsQueueService manager;
    late MockTtsDatasource mockDatasource;
    late InterruptionService interruptionService;
    late MockVoiceEffectsService mockVoiceEffectsService;

    setUp(() {
      mockDatasource = MockTtsDatasource();
      interruptionService = InterruptionService();
      mockVoiceEffectsService = MockVoiceEffectsService();
      manager = TtsQueueService(
        ttsSynthesizer: mockDatasource,
        interruptionService: interruptionService,
        voiceEffectsService: mockVoiceEffectsService,
      );

      // Setup default behavior for voice effects service
      when(
        () => mockVoiceEffectsService.applyVoiceEffects(any(), any()),
      ).thenAnswer((_) async => '/path/to/audio.wav');
    });

    tearDown(() {
      manager.dispose();
      interruptionService.dispose();
    });

    group('pending speech', () {
      Future<void> enqueue(String text) => manager.enqueue(
        text: text,
        language: 'en',
        voiceEffect: VoiceEffect.none,
      );

      test('a failed synthesis drains the queue', () async {
        when(
          () => mockDatasource.synthesize(
            text: any(named: 'text'),
            language: any(named: 'language'),
            voiceEffect: any(named: 'voiceEffect'),
          ),
        ).thenThrow(StateError('models missing'));
        int drained = 0;
        final StreamSubscription<void> sub = manager.drained.listen(
          (_) => drained++,
        );

        await enqueue('Hello.');
        await Future<void>.delayed(Duration.zero);

        expect(manager.hasPendingSpeech, isFalse);
        expect(drained, 1);
        await sub.cancel();
      });

      test(
        'synthesized audio stays pending until its playback starts',
        () async {
          when(
            () => mockDatasource.synthesize(
              text: any(named: 'text'),
              language: any(named: 'language'),
              voiceEffect: any(named: 'voiceEffect'),
            ),
          ).thenAnswer((_) async => '/raw.wav');
          int drained = 0;
          final StreamSubscription<void> sub = manager.drained.listen(
            (_) => drained++,
          );
          final Future<String> path = manager.audioStream.first;

          await enqueue('Hello.');
          final String audio = await path;
          expect(manager.hasPendingSpeech, isTrue);
          expect(drained, 0);

          expect(manager.consumeText(audio), 'Hello.');
          await Future<void>.delayed(Duration.zero);
          expect(manager.hasPendingSpeech, isFalse);
          expect(drained, 1);
          await sub.cancel();
        },
      );

      test('a cue-only item drains the queue', () async {
        int drained = 0;
        final StreamSubscription<void> sub = manager.drained.listen(
          (_) => drained++,
        );

        await manager.enqueue(
          text: '',
          language: 'en',
          voiceEffect: VoiceEffect.none,
          cues: const <AvatarCue>[AvatarCue.gesture(AvatarGesture.wave)],
        );
        await Future<void>.delayed(Duration.zero);

        expect(manager.hasPendingSpeech, isFalse);
        expect(drained, 1);
        await sub.cancel();
      });
    });

    test('deleteAudio removes the file via the synthesizer', () async {
      final Directory tmp = await Directory.systemTemp.createTemp('tts-del');
      final File wav = File('${tmp.path}/1.wav');
      await wav.writeAsBytes(<int>[1]);

      final TtsQueueService service = TtsQueueService(
        ttsSynthesizer: mockDatasource,
        interruptionService: interruptionService,
        voiceEffectsService: mockVoiceEffectsService,
      );
      when(() => mockDatasource.delete(any())).thenAnswer((
        Invocation inv,
      ) async {
        final File f = File(inv.positionalArguments[0] as String);
        if (await f.exists()) {
          await f.delete();
        }
      });

      await service.deleteAudio(wav.path);
      expect(await wav.exists(), isFalse);
      service.dispose();
      await tmp.delete(recursive: true);
    });

    test('a cue-only item emits its cues without synthesizing audio', () async {
      final List<List<AvatarCue>> emitted = <List<AvatarCue>>[];
      final StreamSubscription<List<AvatarCue>> subscription = manager
          .cueOnlyStream
          .listen(emitted.add);

      await manager.enqueue(
        text: '',
        language: 'en',
        voiceEffect: VoiceEffect.none,
        cues: const <AvatarCue>[AvatarCue.gesture(AvatarGesture.wave)],
      );
      await Future<void>.delayed(Duration.zero);

      expect(emitted, <List<AvatarCue>>[
        const <AvatarCue>[AvatarCue.gesture(AvatarGesture.wave)],
      ]);
      verifyNever(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      );
      await subscription.cancel();
    });

    test('a failed synthesis still gives its cues', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenThrow(Exception('TTS failed'));
      final List<List<AvatarCue>> emitted = <List<AvatarCue>>[];
      final StreamSubscription<List<AvatarCue>> subscription = manager
          .cueOnlyStream
          .listen(emitted.add);

      await manager.enqueue(
        text: 'Hello.',
        language: 'en',
        voiceEffect: VoiceEffect.none,
        cues: const <AvatarCue>[AvatarCue.gesture(AvatarGesture.wave)],
      );
      await Future<void>.delayed(Duration.zero);

      expect(emitted, hasLength(1));
      await subscription.cancel();
    });

    test('should process items in priority order', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/audio1.wav');

      final List<String> audioPaths = <String>[];
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(audioPaths.add);

      // Enqueue with different priorities
      unawaited(
        manager.enqueue(
          text: 'Low priority',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
          priority: TtsPriority.low,
        ),
      );

      unawaited(
        manager.enqueue(
          text: 'High priority',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
          priority: TtsPriority.high,
        ),
      );

      // Wait for processing
      await Future<void>.delayed(const Duration(milliseconds: 500));

      // High priority should be processed first
      expect(audioPaths.length, greaterThan(0));

      await subscription.cancel();
    });

    test('sentences of one priority keep the order they came in', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) => Completer<String>().future);
      for (final (String, TtsPriority) item in <(String, TtsPriority)>[
        ('Playing.', TtsPriority.normal),
        ('Two.', TtsPriority.normal),
        ('Low.', TtsPriority.low),
        ('Three.', TtsPriority.normal),
        ('High.', TtsPriority.high),
      ]) {
        unawaited(
          manager.enqueue(
            text: item.$1,
            language: 'en',
            voiceEffect: VoiceEffect.none,
            priority: item.$2,
          ),
        );
      }
      await pumpEventQueue();

      expect(
        manager.queue
            .map((TtsQueueItem item) => item.text)
            .where((String text) => text != 'Playing.'),
        <String>['High.', 'Two.', 'Three.', 'Low.'],
      );
    });

    test('should clear queue', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/audio.wav');

      // Pause processing so queue doesn't get processed
      manager.setPaused(true);

      unawaited(
        manager.enqueue(
          text: 'Test',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
        ),
      );

      // Wait a bit for enqueue to complete
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(manager.queue.length, 1);

      manager.clear();

      expect(manager.queue.length, 0);
    });

    test(
      'does not emit audio after clear() during in-flight synthesis',
      () async {
        // Hold synthesis in flight.
        final Completer<String> synthesisGate = Completer<String>();
        when(
          () => mockDatasource.synthesize(
            text: any(named: 'text'),
            language: any(named: 'language'),
            voiceEffect: any(named: 'voiceEffect'),
          ),
        ).thenAnswer((_) => synthesisGate.future);

        final List<String> audioPaths = <String>[];
        final StreamSubscription<String> subscription = manager.audioStream
            .listen(audioPaths.add);

        unawaited(
          manager.enqueue(
            text: 'Slow sentence',
            language: 'fr',
            voiceEffect: VoiceEffect.none,
          ),
        );

        // Wait until synthesis is in flight, then interrupt.
        await Future<void>.delayed(const Duration(milliseconds: 100));
        manager.clear();

        // Synthesis completes after the clear — its result must be dropped.
        synthesisGate.complete('/path/to/late.wav');
        await Future<void>.delayed(const Duration(milliseconds: 100));

        expect(audioPaths, isEmpty);
        expect(manager.isProcessing, isFalse);

        await subscription.cancel();
      },
    );

    test('should skip empty text', () async {
      unawaited(
        manager.enqueue(
          text: '   ',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
        ),
      );

      // Wait a bit
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(manager.queue.length, 0);
    });

    test('should pause and resume processing', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/audio.wav');

      manager.setPaused(true);

      unawaited(
        manager.enqueue(
          text: 'Test',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
        ),
      );

      // Wait a bit
      await Future<void>.delayed(const Duration(milliseconds: 100));

      // Should not process when paused
      expect(manager.isProcessing, false);

      // Resume
      manager.setPaused(false);

      // Wait for processing to start
      await Future<void>.delayed(const Duration(milliseconds: 200));

      // Should be processing now
      expect(manager.queue.length, lessThan(1));
    });

    test('should handle processing errors gracefully', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenThrow(Exception('TTS failed'));

      final List<String> audioPaths = <String>[];
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(audioPaths.add);

      unawaited(
        manager.enqueue(
          text: 'Test',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
        ),
      );

      // Wait for processing
      await Future<void>.delayed(const Duration(milliseconds: 500));

      // Queue should be empty even after error
      expect(manager.queue.length, 0);

      await subscription.cancel();
    });

    test('should continue processing after first generated item', () async {
      int generatedCount = 0;
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async {
        generatedCount++;
        return '/path/to/audio_$generatedCount.wav';
      });
      // Echo the raw path so the emitted paths reflect synthesis order.
      when(
        () => mockVoiceEffectsService.applyVoiceEffects(any(), any()),
      ).thenAnswer(
        (Invocation inv) async => inv.positionalArguments[0] as String,
      );

      final List<String> audioPaths = <String>[];
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(audioPaths.add);

      await manager.enqueue(
        text: 'First',
        language: 'fr',
        voiceEffect: VoiceEffect.none,
      );
      await manager.enqueue(
        text: 'Second',
        language: 'fr',
        voiceEffect: VoiceEffect.none,
      );

      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(audioPaths.length, 2);
      expect(audioPaths.first, '/path/to/audio_1.wav');
      expect(audioPaths.last, '/path/to/audio_2.wav');

      await subscription.cancel();
    });

    test('peekText reads the parked sentence without consuming it', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/raw.wav');

      final Completer<String> emitted = Completer<String>();
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(emitted.complete);

      await manager.enqueue(
        text: '  Hello there.  ',
        language: 'en',
        voiceEffect: VoiceEffect.none,
      );
      final String path = await emitted.future;

      expect(manager.peekText(path), 'Hello there.');
      expect(manager.peekText(path), 'Hello there.');
      expect(manager.hasPendingSpeech, isTrue);
      expect(manager.consumeText(path), 'Hello there.');
      expect(manager.peekText(path), isNull);
      expect(manager.peekText('/unknown.wav'), isNull);

      await subscription.cancel();
    });

    test(
      'peekLanguage reads the parked language without consuming it',
      () async {
        when(
          () => mockDatasource.synthesize(
            text: any(named: 'text'),
            language: any(named: 'language'),
            voiceEffect: any(named: 'voiceEffect'),
          ),
        ).thenAnswer((_) async => '/path/to/raw.wav');

        final Completer<String> emitted = Completer<String>();
        final StreamSubscription<String> subscription = manager.audioStream
            .listen(emitted.complete);

        await manager.enqueue(
          text: 'Bonjour.',
          language: 'fr',
          voiceEffect: VoiceEffect.none,
        );
        final String path = await emitted.future;

        expect(manager.peekLanguage(path), 'fr');
        expect(manager.peekLanguage(path), 'fr');
        expect(manager.peekLanguage('/unknown.wav'), isNull);
        // Playback consumes the sentence: its language goes with it.
        manager.consumeText(path);
        expect(manager.peekLanguage(path), isNull);

        await subscription.cancel();
      },
    );

    test('clear drops the parked languages', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/raw.wav');

      final Completer<String> emitted = Completer<String>();
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(emitted.complete);

      await manager.enqueue(
        text: 'Hello.',
        language: 'en',
        voiceEffect: VoiceEffect.none,
      );
      final String path = await emitted.future;
      expect(manager.peekLanguage(path), 'en');
      manager.clear();
      expect(manager.peekLanguage(path), isNull);

      await subscription.cancel();
    });

    test('consumeText returns the sentence once, then null', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/raw.wav');

      final Completer<String> emitted = Completer<String>();
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(emitted.complete);

      await manager.enqueue(
        text: '  Hello there.  ',
        language: 'en',
        voiceEffect: VoiceEffect.none,
      );
      final String path = await emitted.future;

      expect(manager.consumeText(path), 'Hello there.');
      expect(manager.consumeText(path), isNull);

      await subscription.cancel();
    });

    test('clear() drops texts not yet consumed', () async {
      when(
        () => mockDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/raw.wav');

      final Completer<String> emitted = Completer<String>();
      final StreamSubscription<String> subscription = manager.audioStream
          .listen(emitted.complete);

      await manager.enqueue(
        text: 'Hello there.',
        language: 'en',
        voiceEffect: VoiceEffect.none,
      );
      final String path = await emitted.future;
      manager.clear();

      expect(manager.consumeText(path), isNull);

      await subscription.cancel();
    });

    group('peekAnalysisPath', () {
      setUp(() {
        when(
          () => mockDatasource.synthesize(
            text: any(named: 'text'),
            language: any(named: 'language'),
            voiceEffect: any(named: 'voiceEffect'),
          ),
        ).thenAnswer((_) async => '/path/to/raw.wav');
      });

      /// Enqueues one robocop sentence; the path it is played from.
      Future<String> speak() async {
        final Future<String> played = manager.audioStream.first;
        await manager.enqueue(
          text: 'I am the law.',
          language: 'en',
          voiceEffect: VoiceEffect.robocop,
        );
        return played;
      }

      void effectWrites(String processedPath) => when(
        () => mockVoiceEffectsService.applyVoiceEffects(any(), any()),
      ).thenAnswer((_) async => processedPath);

      test('is the dry WAV when the effect wrote a new file', () async {
        effectWrites('/path/to/raw_fx.wav');

        final String played = await speak();

        expect(played, '/path/to/raw_fx.wav');
        expect(manager.peekAnalysisPath(played), '/path/to/raw.wav');
        // A peek: still there for the next read.
        expect(manager.peekAnalysisPath(played), '/path/to/raw.wav');
      });

      test('is the played path when no new file was written', () async {
        effectWrites('/path/to/raw.wav');

        final String played = await speak();

        expect(manager.peekAnalysisPath(played), '/path/to/raw.wav');
        expect(manager.peekAnalysisPath('/unknown.wav'), '/unknown.wav');
      });

      test('goes with the parked text when playback consumes it', () async {
        effectWrites('/path/to/raw_fx.wav');
        final String played = await speak();

        manager.consumeText(played);

        expect(manager.peekAnalysisPath(played), played);
      });

      test('is cleared with the queue', () async {
        effectWrites('/path/to/raw_fx.wav');
        final String played = await speak();

        manager.clear();

        expect(manager.peekAnalysisPath(played), played);
      });
    });
  });

  group('Interruption', () {
    late MockTtsDatasource mockTtsDatasource;
    late InterruptionService interruptionService;
    late TtsQueueService queueManager;
    late MockVoiceEffectsService mockVoiceEffectsService;

    setUp(() {
      mockTtsDatasource = MockTtsDatasource();
      interruptionService = InterruptionService();
      mockVoiceEffectsService = MockVoiceEffectsService();

      when(
        () => mockTtsDatasource.synthesize(
          text: any(named: 'text'),
          language: any(named: 'language'),
          voiceEffect: any(named: 'voiceEffect'),
        ),
      ).thenAnswer((_) async => '/path/to/audio.mp3');

      // Setup default behavior for voice effects service
      when(
        () => mockVoiceEffectsService.applyVoiceEffects(any(), any()),
      ).thenAnswer((_) async => '/path/to/audio.mp3');
    });

    tearDown(() {
      queueManager.dispose();
      interruptionService.dispose();
    });

    test('should clear queue when interrupted', () async {
      // Arrange
      queueManager = TtsQueueService(
        ttsSynthesizer: mockTtsDatasource,
        interruptionService: interruptionService,
        voiceEffectsService: mockVoiceEffectsService,
      );

      // Pause processing to keep items in queue
      queueManager.setPaused(true);

      // Enqueue multiple items
      await queueManager.enqueue(
        text: 'First',
        language: 'fr',
        voiceEffect: VoiceEffect.none,
      );
      await queueManager.enqueue(
        text: 'Second',
        language: 'fr',
        voiceEffect: VoiceEffect.none,
      );

      // Wait for enqueue to complete
      await Future<dynamic>.delayed(const Duration(milliseconds: 100));
      expect(queueManager.queue.length, greaterThan(0));

      // Act
      await interruptionService.interrupt();
      await Future<dynamic>.delayed(const Duration(milliseconds: 200));

      // Assert
      expect(queueManager.queue.length, 0);
      expect(queueManager.isProcessing, false);
    });

    test('drops texts not yet consumed when interrupted', () async {
      queueManager = TtsQueueService(
        ttsSynthesizer: mockTtsDatasource,
        interruptionService: interruptionService,
        voiceEffectsService: mockVoiceEffectsService,
      );
      final Completer<String> emitted = Completer<String>();
      final StreamSubscription<String> subscription = queueManager.audioStream
          .listen(emitted.complete);

      await queueManager.enqueue(
        text: 'First',
        language: 'fr',
        voiceEffect: VoiceEffect.none,
      );
      final String path = await emitted.future;

      await interruptionService.interrupt();
      await Future<void>.delayed(Duration.zero);

      expect(queueManager.consumeText(path), isNull);

      await subscription.cancel();
    });
  });
}
