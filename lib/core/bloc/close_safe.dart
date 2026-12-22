import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../utils/logger.dart';

/// Makes a Cubit safe against work that ends after its screen closed, and
/// against an action started twice. Every cubit of the app uses it:
///
/// ```dart
/// class ShopCubit extends Cubit<ShopState> with CloseSafe<ShopState> {
///   Future<void> buy(String id) => runExclusive(('buy', id), () async {
///     emit(state.copyWith(buying: id));
///     final Either<Failure, Receipt> result = await _shop.buy(id);
///     emit(...); // ignored if the screen closed meanwhile
///   });
/// }
/// ```
///
/// With both mixins, write `with CloseSafe<S>, LatestRequestWins<S>`.
///
/// Only the state update is skipped: the code after it still runs. Return on
/// `isClosed` before a side effect that must not happen once the screen is
/// gone. An ignored update is logged at debug level, because it can also mean
/// that a subscription or a timer was not cancelled in `close()`.
mixin CloseSafe<S> on Cubit<S> {
  final Set<Object> _running = <Object>{};

  /// Does nothing once the cubit is closed (a plain Cubit throws a
  /// `StateError` there, which also skips the rest of the method).
  @override
  void emit(S state) {
    if (isClosed) {
      AppLogger.debug('State ignored: already closed', tag: '$runtimeType');
      return;
    }
    super.emit(state);
  }

  /// Runs [action] unless a call with the same [key] is still running: a
  /// second tap on Buy or Save does nothing. The ignored call returns at once.
  /// An error of [action] reaches the caller that started it, and the key is
  /// free again.
  ///
  /// For reads use `runLatest`, where the newest request wins instead.
  @protected
  Future<void> runExclusive(Object key, Future<void> Function() action) async {
    if (isClosed || !_running.add(key)) {
      return;
    }
    try {
      await action();
    } finally {
      _running.remove(key);
    }
  }
}
