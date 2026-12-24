import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/core/services/audio/voice_effects_service.dart';
import 'package:yofardev_ai/features/sound/sound.dart';
import 'package:yofardev_ai/features/sound/domain/tts_queue_item.dart';

/// One synthesis in flight, answered or failed by the test.
class _Call {
  _Call(this.text);
  final String text;
  final Completer<String> result = Completer<String>();
}

class _GatedSynthesizer implements TtsSynthesizer {
  final List<_Call> calls = <_Call>[];
  final List<String> deleted = <String>[];

  List<String> get texts => <String>[for (final _Call c in calls) c.text];

  @override
  Future<String> synthesize({
    required String text,
    required String language,
    required VoiceEffect voiceEffect,
  }) {
    final _Call call = _Call(text);
    calls.add(call);
    return call.result.future;
  }

  @override
  Future<void> delete(String path) async => deleted.add(path);
}

/// A sentence still synthesizing when the speech is interrupted must leave
/// the queue of the next reply alone, whichever way it ends.
void main() {
  late InterruptionService interruption;
  late _GatedSynthesizer synthesizer;
  late TtsQueueService queue;
  late List<String> played;

  setUp(() {
    interruption = InterruptionService();
    synthesizer = _GatedSynthesizer();
    queue = TtsQueueService(
      ttsSynthesizer: synthesizer,
      interruptionService: interruption,
      voiceEffectsService: VoiceEffectsService(),
    );
    played = <String>[];
    queue.audioStream.listen(played.add);
  });

  tearDown(() {
    queue.dispose();
    interruption.dispose();
  });

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  void enqueue(String text, {TtsPriority priority = TtsPriority.normal}) =>
      unawaited(
        queue.enqueue(
          text: text,
          language: 'en',
          voiceEffect: VoiceEffect.none,
          priority: priority,
        ),
      );

  /// "Old" is synthesizing, then the user interrupts and a new reply queues
  /// two sentences: the first one is synthesizing too.
  Future<void> interruptIntoNewReply() async {
    enqueue('Old');
    await flush();
    queue.clear();
    enqueue('New 1');
    enqueue('New 2');
    await flush();
    expect(synthesizer.texts, <String>['Old', 'New 1']);
  }

  test('the old sentence arriving late starts nothing twice', () async {
    await interruptIntoNewReply();

    synthesizer.calls[0].result.complete('/tmp/old.wav');
    await flush();
    enqueue('New 3');
    await flush();

    expect(synthesizer.texts, <String>['Old', 'New 1']);
    expect(played, isEmpty);
    expect(queue.hasPendingSpeech, isTrue);

    synthesizer.calls[1].result.complete('/tmp/1.wav');
    await flush();
    synthesizer.calls[2].result.complete('/tmp/2.wav');
    await flush();
    synthesizer.calls[3].result.complete('/tmp/3.wav');
    await flush();

    expect(synthesizer.texts, <String>['Old', 'New 1', 'New 2', 'New 3']);
    expect(played, <String>['/tmp/1.wav', '/tmp/2.wav', '/tmp/3.wav']);
  });

  test(
    'the old sentence failing late drops nothing of the new reply',
    () async {
      await interruptIntoNewReply();

      synthesizer.calls[0].result.completeError(StateError('engine reset'));
      await flush();

      expect(queue.queue.map((TtsQueueItem i) => i.text), <String>[
        'New 1',
        'New 2',
      ]);
    },
  );

  test('the old sentence failing with an empty queue throws nothing', () async {
    enqueue('Old');
    await flush();
    queue.clear();

    synthesizer.calls[0].result.completeError(StateError('engine reset'));
    await flush();

    expect(queue.isProcessing, isFalse);
    expect(queue.hasPendingSpeech, isFalse);
  });

  test('the audio of a cleared sentence is deleted', () async {
    enqueue('Old');
    await flush();
    queue.clear();
    synthesizer.calls[0].result.complete('/tmp/old.wav');
    await flush();

    expect(synthesizer.deleted, <String>['/tmp/old.wav']);
  });

  test('an item of higher priority inserted while a sentence synthesizes is '
      'neither lost nor replaced by it', () async {
    enqueue('Normal');
    await flush();
    enqueue('Urgent', priority: TtsPriority.high);
    synthesizer.calls[0].result.complete('/tmp/normal.wav');
    await flush();
    expect(synthesizer.texts, <String>['Normal', 'Urgent']);

    synthesizer.calls[1].result.complete('/tmp/urgent.wav');
    await flush();
    expect(played, <String>['/tmp/normal.wav', '/tmp/urgent.wav']);
    expect(queue.queue, isEmpty);
  });
}
