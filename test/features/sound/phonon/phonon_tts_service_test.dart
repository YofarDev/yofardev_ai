import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/failure.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_model_installer.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_service.dart';
import 'package:yofardev_ai/features/sound/domain/tts_engine_status.dart';

import 'phonon_test_fakes.dart';

void main() {
  PhononTtsService service({
    FakePhononModelInstaller? installer,
    FakePhononTtsEngine? engine,
  }) => PhononTtsService(
    installer: installer ?? FakePhononModelInstaller(),
    engine: engine ?? FakePhononTtsEngine(),
  );

  test('starts not installed and ends ready after install and load', () async {
    final FakePhononTtsEngine engine = FakePhononTtsEngine();
    final PhononTtsService subject = service(engine: engine);
    final List<TtsEngineStatus> seen = <TtsEngineStatus>[];
    subject.status.listen(seen.add);
    expect(subject.current, const TtsEngineStatus.notInstalled());

    await subject.install();
    await Future<void>.delayed(Duration.zero);

    expect(subject.current, const TtsEngineStatus.ready());
    expect(engine.loads, 1);
    expect(engine.loadedDir, '/models/phonon');
    expect(seen, const <TtsEngineStatus>[
      TtsEngineStatus.extracting(),
      TtsEngineStatus.loading(),
      TtsEngineStatus.ready(),
    ]);
  });

  test('skips the extracting step when nothing has to be copied', () async {
    final FakePhononTtsEngine engine = FakePhononTtsEngine();
    final PhononTtsService subject = service(
      installer: FakePhononModelInstaller(copies: false),
      engine: engine,
    );

    await subject.install();

    expect(subject.current, const TtsEngineStatus.ready());
    expect(engine.loads, 1);
  });

  test('missing assets are failed(StorageFailure), never thrown', () async {
    final FakePhononTtsEngine engine = FakePhononTtsEngine();
    final PhononTtsService subject = service(
      installer: FakePhononModelInstaller(
        error: const PhononAssetsMissing('assets/phonon/model.q8.gguf'),
      ),
      engine: engine,
    );

    await subject.install();

    final TtsEngineStatus status = subject.current;
    expect(status, isA<TtsEngineFailed>());
    expect((status as TtsEngineFailed).failure, isA<StorageFailure>());
    expect(engine.loads, 0);
  });

  test('an engine load failure is failed(TtsFailure)', () async {
    final PhononTtsService subject = service(
      engine: FakePhononTtsEngine(loadError: StateError('bad model')),
    );

    await subject.install();

    final TtsEngineStatus status = subject.current;
    expect(status, isA<TtsEngineFailed>());
    expect((status as TtsEngineFailed).failure, isA<TtsFailure>());
  });

  test('retry after a failure installs and loads', () async {
    final FakePhononTtsEngine engine = FakePhononTtsEngine();
    final _FlakyInstaller installer = _FlakyInstaller();
    final PhononTtsService subject = service(
      installer: installer,
      engine: engine,
    );
    await subject.install();
    expect(subject.current, isA<TtsEngineFailed>());

    installer.failing = false;
    await subject.install();

    expect(subject.current, const TtsEngineStatus.ready());
    expect(installer.installs, 2);
    expect(engine.loads, 1);
  });

  test('install is single-flight and a no-op once ready', () async {
    final FakePhononTtsEngine engine = FakePhononTtsEngine();
    final FakePhononModelInstaller installer = FakePhononModelInstaller(
      copies: false,
    )..gate = Completer<void>();
    final PhononTtsService subject = service(
      installer: installer,
      engine: engine,
    );

    final Future<void> first = subject.install();
    final Future<void> second = subject.install();
    expect(installer.installs, 1);
    installer.gate!.complete();
    await Future.wait(<Future<void>>[first, second]);
    await subject.install();

    expect(installer.installs, 1);
    expect(engine.loads, 1);
  });
}

class _FlakyInstaller extends FakePhononModelInstaller {
  bool failing = true;

  @override
  Future<String> install({void Function()? onInstall}) async {
    if (failing) {
      installs++;
      throw const PhononAssetsMissing('assets/phonon/config.json');
    }
    return super.install(onInstall: onInstall);
  }
}
