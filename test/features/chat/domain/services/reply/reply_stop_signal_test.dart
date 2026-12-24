import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/audio/interruption_service.dart';
import 'package:yofardev_ai/features/chat/domain/services/reply/reply_stop_signal.dart';

void main() {
  late InterruptionService interruptions;
  late ReplyStopSignal stop;

  setUp(() {
    interruptions = InterruptionService();
    stop = ReplyStopSignal(interruptions, onStop: () {});
  });

  tearDown(() {
    stop.dispose();
    interruptions.dispose();
  });

  test('stays stopped when the next reply resets the service', () async {
    await interruptions.interrupt();
    await pumpEventQueue();
    interruptions.reset();

    expect(stop.isStopped, isTrue);
  });

  test('does not wait for a future that never completes', () async {
    final Future<int?> guarded = stop.guard(Completer<int>().future);
    await interruptions.interrupt();

    expect(await guarded, isNull);
  });

  test('closes a stalled stream and cancels its source', () async {
    bool cancelled = false;
    final StreamController<int> source = StreamController<int>(
      // A provider that never acknowledges the cancel.
      onCancel: () {
        cancelled = true;
        return Completer<void>().future;
      },
    )..add(1);
    final Future<List<int>> received = stop.cut(source.stream).toList();
    await pumpEventQueue();
    await interruptions.interrupt();

    expect(await received, <int>[1]);
    expect(cancelled, isTrue);
  });

  test('passes everything through while the reply goes on', () async {
    expect(await stop.guard(Future<int>.value(1)), 1);
    expect(
      await stop.cut(Stream<int>.fromIterable(<int>[1, 2])).toList(),
      <int>[1, 2],
    );
  });
}
