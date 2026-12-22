import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/bloc/close_safe.dart';
import 'package:yofardev_ai/core/bloc/latest_request_wins.dart';

/// Minimal cubit using both mixins, in the order the generated cubits use.
class _ProbeCubit extends Cubit<int>
    with CloseSafe<int>, LatestRequestWins<int> {
  _ProbeCubit() : super(0);

  int runs = 0;

  Future<void> addAfter(Future<void> work) async {
    await work;
    emit(state + 1);
  }

  Future<void> save(Object key, Future<void> Function() work) =>
      runExclusive(key, () {
        runs++;
        return work();
      });
}

void main() {
  late _ProbeCubit cubit;

  setUp(() => cubit = _ProbeCubit());

  tearDown(() => cubit.close());

  test('an update that ends after close is ignored without an error', () async {
    final Completer<void> work = Completer<void>();
    final Future<void> pending = cubit.addAfter(work.future);

    await cubit.close();
    work.complete();
    await pending;

    expect(cubit.state, 0);
  });

  test('an open cubit still emits', () async {
    await cubit.addAfter(Future<void>.value());

    expect(cubit.state, 1);
  });

  group('runExclusive', () {
    test('ignores a second call until the first one ends', () async {
      final Completer<void> first = Completer<void>();
      final Future<void> running = cubit.save('save', () => first.future);

      await cubit.save('save', () async {});
      expect(cubit.runs, 1);

      first.complete();
      await running;
      await cubit.save('save', () async {});
      expect(cubit.runs, 2);
    });

    test('other keys are not blocked', () async {
      final Completer<void> first = Completer<void>();
      final Future<void> running = cubit.save(('buy', 1), () => first.future);

      await cubit.save(('buy', 2), () async {});
      await cubit.save(('buy', 1), () async {});
      expect(cubit.runs, 2);

      first.complete();
      await running;
    });

    test('an error reaches the caller and frees the key', () async {
      await expectLater(
        cubit.save('save', () async => throw StateError('refused')),
        throwsStateError,
      );

      await cubit.save('save', () async {});
      expect(cubit.runs, 2);
    });

    test('an action that calls itself does not wait for ever', () async {
      await cubit
          .save('save', () => cubit.save('save', () async {}))
          .timeout(const Duration(seconds: 1));

      expect(cubit.runs, 1);
    });

    test('does nothing once closed', () async {
      await cubit.close();
      await cubit.save('save', () async {});

      expect(cubit.runs, 0);
    });
  });
}
