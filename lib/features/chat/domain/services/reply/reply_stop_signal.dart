import 'dart:async';

import '../../../../../core/services/audio/interruption_service.dart';

/// The stop signal of one reply.
///
/// [InterruptionService.isInterrupted] is reset by the next reply, so a reply
/// still waiting on a stalled stream or a tool when a new one starts cannot
/// rely on it: once stopped, this signal stays stopped.
class ReplyStopSignal {
  /// Listens from the start, so an interruption during any wait of the reply
  /// ends it at once. [onStop] runs on every interruption.
  ReplyStopSignal(this._interruptions, {required void Function() onStop}) {
    _subscription = _interruptions.interruptionStream.listen((_) {
      if (!_stopped.isCompleted) _stopped.complete();
      onStop();
    });
  }

  final InterruptionService _interruptions;
  final Completer<void> _stopped = Completer<void>();
  late final StreamSubscription<void> _subscription;

  bool get isStopped => _stopped.isCompleted || _interruptions.isInterrupted;

  /// [future]'s value, or null as soon as the reply is stopped. A later error
  /// from [future] is dropped.
  Future<T?> guard<T>(Future<T> future) =>
      Future.any(<Future<T?>>[future, _stopped.future.then<T?>((_) => null)]);

  /// [source] until the reply is stopped: then its subscription is cancelled,
  /// without waiting for it, and the returned stream closes at once.
  Stream<T> cut<T>(Stream<T> source) {
    StreamSubscription<T>? subscription;
    // Never awaited: a stalled source may not acknowledge the cancel.
    void release() {
      final StreamSubscription<T>? released = subscription;
      subscription = null;
      if (released != null) unawaited(released.cancel());
    }

    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () {
        subscription = source.listen(
          controller.add,
          onError: controller.addError,
          onDone: () {
            subscription = null;
            unawaited(controller.close());
          },
        );
        unawaited(
          _stopped.future.then((_) {
            release();
            if (!controller.isClosed) unawaited(controller.close());
          }),
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: release,
    );
    return controller.stream;
  }

  void dispose() => unawaited(_subscription.cancel());
}
