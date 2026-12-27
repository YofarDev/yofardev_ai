import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/chat.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/core/services/audio/audio_amplitude_service.dart';
import 'package:yofardev_ai/core/services/audio/audio_player_service.dart';
import 'package:yofardev_ai/core/services/llm/llm_stream_chunk.dart';
import 'package:yofardev_ai/features/chat/presentation/bloc/chat_tts_cubit.dart';
import 'package:yofardev_ai/features/talking/talking.dart';

import '../../home/presentation/widgets/stage/real_reply_rig.dart';

/// Plays every file for longer than a test lasts.
class _Player extends Mock implements AudioPlayerService {
  @override
  Stream<void> get onPlaybackComplete => const Stream<void>.empty();

  @override
  ValueListenable<bool> get paused => ValueNotifier<bool>(false);

  @override
  Future<Duration> play(String path) async => const Duration(seconds: 2);

  @override
  Future<void> preload(String path) async {}

  @override
  Future<void> stop() async {}
}

class _Amplitudes extends Mock implements AudioAmplitudeService {
  @override
  Future<List<int>> extractAmplitudes(String audioPath) async => <int>[1, 2, 3];
}

/// Sending a message while the previous reply is still written or spoken.
void main() {
  late RealReplyRig rig;
  late ChatTtsCubit voice;

  setUpAll(() async {
    await initializeDateFormatting('en', null);
    Intl.defaultLocale = 'en';
    RealReplyRig.registerFallbacks();
  });

  setUp(() {
    rig = RealReplyRig();
    final _Amplitudes amplitudes = _Amplitudes();
    when(
      () => amplitudes.analyzeSpeech(
        any(),
        text: any(named: 'text'),
        language: any(named: 'language'),
      ),
    ).thenAnswer((_) async => null);
    voice = ChatTtsCubit(
      ttsQueueManager: rig.ttsQueue,
      audioAmplitudeService: amplitudes,
      audioPlayerService: _Player(),
      interruptionService: rig.interruption,
      ttsPlaybackService: rig.playback,
      speechPreroll: Duration.zero,
    );
  });
  tearDown(() async {
    await voice.close();
    await rig.close();
  });

  Future<void> wait(int milliseconds) =>
      Future<void>.delayed(Duration(milliseconds: milliseconds));

  Future<void> send(String prompt) {
    unawaited(
      rig.chat.streamResponse(
        prompt,
        onlyText: false,
        avatar: const Avatar(),
        currentChat: const Chat(id: 'c'),
        language: 'en',
        functionCallingEnabled: false,
      ),
    );
    return wait(20);
  }

  void feed(int request, String text) => rig.requests[request].add(
    LlmStreamChunk.text(content: text, isComplete: false),
  );

  test('the old reply says nothing more', () async {
    rig.synthesizer.fails = true;
    await send('A');
    feed(0, '{"message": "Old one. Old two');
    await wait(20);
    await send('B');
    feed(0, ' ends. Old three. Old');
    feed(1, '{"message": "Fresh one. Fresh two. Fr');
    await wait(30);

    expect(rig.synthesizer.texts, <String>[
      'Old one.',
      'Fresh one.',
      'Fresh two.',
    ]);
  });

  for (final bool speaking in <bool>[false, true]) {
    test('he goes on thinking, never idle '
        '(${speaking ? 'speaking' : 'silent'} when it was sent)', () async {
      rig.synthesizer.gate = Completer<String>()..complete('/tmp/a.wav');
      await send('A');
      if (speaking) {
        feed(0, '{"message": "Old one. Old two. Old');
        await wait(60);
        expect(rig.talking.state.phase, TalkingPhase.speaking);
      }
      final Future<void> sent = send('B');
      // The stop itself passes through idle, but only between microtasks: no
      // frame can show it.
      for (int i = 0; i < 50; i++) {
        await Future<void>.microtask(() {});
      }
      expect(rig.talking.state.phase, TalkingPhase.generating);
      final Set<TalkingPhase> seen = <TalkingPhase>{};
      final StreamSubscription<TalkingState> phases = rig.talking.stream.listen(
        (TalkingState state) => seen.add(state.phase),
      );
      await sent;
      // Longer than the pause he takes before going idle.
      await wait(300);
      await phases.cancel();

      expect(rig.requests, hasLength(2));
      expect(seen, isNot(contains(TalkingPhase.idle)));
      expect(rig.talking.state.phase, TalkingPhase.generating);
    });
  }
}
