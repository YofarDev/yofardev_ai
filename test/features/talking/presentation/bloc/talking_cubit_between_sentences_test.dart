import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/chat_status.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/app_lifecycle_service.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/audio/voice_effects_service.dart';
import 'package:yofardev_ai/features/sound/sound.dart';
import 'package:yofardev_ai/features/talking/data/repositories/talking_repository_impl.dart';
import 'package:yofardev_ai/features/talking/talking.dart';

class _GatedSynthesizer implements TtsSynthesizer {
  final List<Completer<String>> pending = <Completer<String>>[];

  @override
  Future<String> synthesize({
    required String text,
    required String language,
    required VoiceEffect voiceEffect,
  }) {
    final Completer<String> call = Completer<String>();
    pending.add(call);
    return call.future;
  }

  @override
  Future<void> delete(String path) async {}
}

/// Between two sentences of one reply the avatar draws a breath longer than
/// the talking cooldown: the phase must hold, or the Stop button turns into
/// the microphone for a moment.
void main() {
  late AppLifecycleService lifecycle;
  late InterruptionService interruption;
  late _GatedSynthesizer synthesizer;
  late TtsQueueService queue;
  late TtsPlaybackService playback;
  late TalkingCubit talking;
  late List<TalkingPhase> phases;

  const Duration afterCooldown = Duration(milliseconds: 250);

  setUp(() {
    lifecycle = AppLifecycleService();
    interruption = InterruptionService();
    synthesizer = _GatedSynthesizer();
    queue = TtsQueueService(
      ttsSynthesizer: synthesizer,
      interruptionService: interruption,
      voiceEffectsService: VoiceEffectsService(),
    );
    playback = TtsPlaybackService(TalkingRepositoryImpl());
    talking = TalkingCubit(
      TalkingRepositoryImpl(),
      interruption,
      playback,
      lifecycle,
      queue,
    );
    phases = <TalkingPhase>[];
    talking.stream.listen((TalkingState s) => phases.add(s.phase));
  });

  tearDown(() async {
    await talking.close();
    queue.dispose();
    playback.dispose();
    interruption.dispose();
  });

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  void enqueue(String text) => unawaited(
    queue.enqueue(text: text, language: 'en', voiceEffect: VoiceEffect.none),
  );

  void play(String path) => playback.startAmplitudeAnimation(
    path,
    <int>[10, 10, 10],
    const Duration(milliseconds: 30),
    caption: queue.consumeText(path),
  );

  /// The reply is complete, its first sentence speaks, the second one is
  /// still synthesizing.
  Future<void> speakFirstOfTwo() async {
    lifecycle.emitStreamingStateChanged(ChatStatus.typing);
    enqueue('One.');
    enqueue('Two.');
    lifecycle.emitStreamingStateChanged(ChatStatus.success);
    synthesizer.pending[0].complete('/tmp/1.wav');
    await flush();
    play('/tmp/1.wav');
    await flush();
    expect(talking.state.phase, TalkingPhase.speaking);
  }

  test('holds speaking until the next sentence, then idles', () async {
    await speakFirstOfTwo();

    await playback.stop();
    await Future<void>.delayed(afterCooldown);
    expect(talking.state.phase, TalkingPhase.speaking);

    synthesizer.pending[1].complete('/tmp/2.wav');
    await Future<void>.delayed(afterCooldown);
    expect(talking.state.phase, TalkingPhase.speaking);

    play('/tmp/2.wav');
    await flush();
    await playback.stop();
    await Future<void>.delayed(afterCooldown);

    expect(talking.state.phase, TalkingPhase.idle);
    expect(phases.where((TalkingPhase p) => p == TalkingPhase.idle).length, 1);
  });

  test('idles when the next sentence fails to synthesize', () async {
    await speakFirstOfTwo();
    await playback.stop();
    await Future<void>.delayed(afterCooldown);

    synthesizer.pending[1].completeError(StateError('no voice'));
    await Future<void>.delayed(afterCooldown);

    expect(talking.state.phase, TalkingPhase.idle);
  });

  test('a sentence that fails while another speaks does not idle it', () async {
    await speakFirstOfTwo();

    synthesizer.pending[1].completeError(StateError('no voice'));
    await Future<void>.delayed(afterCooldown);
    expect(talking.state.phase, TalkingPhase.speaking);

    await playback.stop();
    await Future<void>.delayed(afterCooldown);
    expect(talking.state.phase, TalkingPhase.idle);
  });

  test('an interruption between two sentences idles at once', () async {
    await speakFirstOfTwo();
    await playback.stop();
    await Future<void>.delayed(afterCooldown);

    await interruption.interrupt();
    await flush();

    expect(talking.state.phase, TalkingPhase.idle);
  });
}
