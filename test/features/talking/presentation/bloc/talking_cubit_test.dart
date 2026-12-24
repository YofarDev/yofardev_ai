import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/performance/speech_timeline.dart';
import 'package:yofardev_ai/core/models/performance/viseme.dart';
import 'package:yofardev_ai/core/models/chat_status.dart';
import 'package:yofardev_ai/core/models/failure.dart';
import 'package:yofardev_ai/core/models/avatar_cue.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';
import 'package:yofardev_ai/core/models/app_lifecycle_event.dart';
import 'package:yofardev_ai/features/sound/sound.dart';
import 'package:yofardev_ai/features/talking/domain/services/tts_playback_service.dart';
import 'package:yofardev_ai/features/talking/presentation/bloc/talking_cubit.dart';
import 'package:yofardev_ai/features/talking/presentation/bloc/talking_state.dart';

class MockTtsPlaybackService implements TtsPlaybackService {
  @override
  void announceSpeech(Duration lead, {Viseme? onset}) {}

  @override
  bool replaceTimeline(String audioPath, SpeechTimeline timeline) => false;

  final StreamController<PlaybackEvent> _controller =
      StreamController<PlaybackEvent>.broadcast();

  @override
  Stream<PlaybackEvent> get events => _controller.stream;

  @override
  Future<void> stop() async {}

  @override
  Future<void> interrupt() async {}

  @override
  Duration get tick => const Duration(milliseconds: 16);

  @override
  void startAmplitudeAnimation(
    String audioPath,
    List<int> amplitudes,
    Duration audioDuration, {
    List<AvatarCue> cues = const <AvatarCue>[],
    String? caption,
    SpeechTimeline? timeline,
  }) {}

  @override
  Duration? get speechPosition => null;

  @override
  void fireCues(List<AvatarCue> cues) {}

  @override
  void cancelAnimation() {}

  @override
  void dispose() {
    _controller.close();
  }
}

void main() {
  group('TalkingCubit', () {
    late TalkingCubit cubit;
    late InterruptionService interruptionService;
    late MockTtsPlaybackService mockPlaybackService;

    setUp(() {
      interruptionService = InterruptionService();
      mockPlaybackService = MockTtsPlaybackService();
      cubit = TalkingCubit(
        interruptionService,
        mockPlaybackService,
        MockAppLifecycleService(),
        SilentTtsQueue(),
      );
    });

    tearDown(() {
      cubit.close();
      interruptionService.dispose();
      mockPlaybackService.dispose();
    });

    test('initial state should be idle', () {
      expect(cubit.state, isA<IdleState>());
      expect(cubit.state.shouldShowTalking, isFalse);
      expect(cubit.state.isPlaying, isFalse);
      expect(cubit.state.isTalking, isFalse);
      expect(cubit.state.status, TalkingStatus.idle);
    });

    group('init', () {
      test('should set state to idle', () async {
        cubit.setSpeakingState();
        expect(cubit.state, isA<SpeakingState>());

        await cubit.init();

        expect(cubit.state, isA<IdleState>());
      });
    });

    group('setSpeakingState', () {
      test('should emit speaking state', () {
        cubit.setSpeakingState();

        expect(cubit.state, isA<SpeakingState>());
        expect(cubit.state.shouldShowTalking, isTrue);
        expect(cubit.state.isPlaying, isTrue);
        expect(cubit.state.status, TalkingStatus.success);
      });
    });

    group('stop', () {
      blocTest<TalkingCubit, TalkingState>(
        'emits idle when stop is called',
        build: () => cubit,
        seed: () => const TalkingState.speaking(),
        act: (TalkingCubit c) => c.stop(),
        expect: () => <TalkingState>[const TalkingState.idle()],
      );
    });

    group('State extensions', () {
      test('generating shows talking without playing audio', () {
        const TalkingState state = TalkingState.generating();

        expect(state.shouldShowTalking, isTrue);
        expect(state.isPlaying, isFalse);
        expect(state.status, TalkingStatus.loading);
      });

      test('waiting plays audio without showing talking', () {
        const TalkingState state = TalkingState.waiting();

        expect(state.shouldShowTalking, isFalse);
        expect(state.isPlaying, isTrue);
      });

      test('idle does neither', () {
        expect(cubit.state.shouldShowTalking, isFalse);
        expect(cubit.state.isPlaying, isFalse);
      });
    });

    group('TalkingState value equality', () {
      test('idle states are equal', () {
        const TalkingState state1 = TalkingState.idle();
        const TalkingState state2 = TalkingState.idle();

        expect(state1, equals(state2));
        expect(state1.hashCode, equals(state2.hashCode));
      });

      test('waiting states are equal', () {
        const TalkingState state1 = TalkingState.waiting();
        const TalkingState state2 = TalkingState.waiting();

        expect(state1, equals(state2));
      });

      test('speaking states are equal', () {
        const TalkingState state1 = TalkingState.speaking();
        const TalkingState state2 = TalkingState.speaking();

        expect(state1, equals(state2));
      });

      test('error states with same message are equal', () {
        const TalkingState state1 = TalkingState.error(
          UnknownFailure('Test error'),
        );
        const TalkingState state2 = TalkingState.error(
          UnknownFailure('Test error'),
        );

        expect(state1, equals(state2));
      });

      test('error states with different messages are not equal', () {
        const TalkingState state1 = TalkingState.error(
          UnknownFailure('Error 1'),
        );
        const TalkingState state2 = TalkingState.error(
          UnknownFailure('Error 2'),
        );

        expect(state1, isNot(equals(state2)));
      });

      test('different state types are not equal', () {
        const TalkingState idle = TalkingState.idle();
        const TalkingState speaking = TalkingState.speaking();

        expect(idle, isNot(equals(speaking)));
      });
    });

    group('Edge cases', () {
      blocTest<TalkingCubit, TalkingState>(
        'multiple rapid state changes',
        build: () => cubit,
        act: (TalkingCubit c) async {
          c.setSpeakingState();
          await c.stop();
          c.setSpeakingState();
          await c.stop();
        },
        expect: () => <TalkingState>[
          const TalkingState.speaking(),
          const TalkingState.idle(),
          const TalkingState.speaking(),
          const TalkingState.idle(),
        ],
      );

      blocTest<TalkingCubit, TalkingState>(
        'calling stop when already idle',
        build: () => cubit,
        seed: () => const TalkingState.idle(),
        act: (TalkingCubit c) => c.stop(),
        expect: () =>
            <TalkingState>[], // No state emitted (same state suppressed)
      );
    });

    group('Interruption', () {
      late InterruptionService interruptionService;
      late MockTtsPlaybackService mockPlaybackService;
      late TalkingCubit cubit;

      setUp(() {
        interruptionService = InterruptionService();
        mockPlaybackService = MockTtsPlaybackService();
      });

      tearDown(() {
        cubit.close();
        interruptionService.dispose();
        mockPlaybackService.dispose();
      });

      blocTest<TalkingCubit, TalkingState>(
        'emits idle when interrupted while speaking',
        build: () {
          cubit = TalkingCubit(
            interruptionService,
            mockPlaybackService,
            MockAppLifecycleService(),
            SilentTtsQueue(),
          );
          return cubit;
        },
        act: (TalkingCubit c) async {
          c.setSpeakingState();
          await interruptionService.interrupt();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        },
        expect: () => <TalkingState>[
          const TalkingState.speaking(),
          const TalkingState.idle(),
        ],
      );
    });
  });
}

/// A TTS queue with nothing pending, whose [drained] the test can fire.
class SilentTtsQueue extends Mock implements TtsQueueService {
  final StreamController<void> drainedController =
      StreamController<void>.broadcast();
  bool pending = false;

  @override
  bool get hasPendingSpeech => pending;

  @override
  Stream<void> get drained => drainedController.stream;
}

class MockAppLifecycleService extends Mock implements AppLifecycleService {
  @override
  Stream<AvatarChangeRequested> get avatarChangeRequestedEvents =>
      const Stream<AvatarChangeRequested>.empty();

  @override
  void emitAvatarChangeRequested(AvatarChangeRequested request) {}

  @override
  Stream<NewChatEntryPayload> get newChatEntryEvents =>
      const Stream<NewChatEntryPayload>.empty();

  @override
  Stream<String> get chatChangedEvents => const Stream<String>.empty();

  @override
  Stream<ChatStatus> get streamingStateChangedEvents =>
      const Stream<ChatStatus>.empty();
}
