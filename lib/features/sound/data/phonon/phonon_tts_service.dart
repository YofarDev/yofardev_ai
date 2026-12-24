import 'dart:async';

import '../../../../core/models/failure.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/services/tts_engine_status_service.dart';
import '../../domain/tts_engine_status.dart';
import 'phonon_model_installer.dart';
import 'phonon_tts_engine.dart';

/// Installs the bundled Phonon model and loads the engine, publishing each
/// step.
class PhononTtsService implements TtsEngineStatusService {
  PhononTtsService({
    required PhononModelInstaller installer,
    required PhononTtsEngine engine,
  }) : _installer = installer,
       _engine = engine;

  final PhononModelInstaller _installer;
  final PhononTtsEngine _engine;
  final StreamController<TtsEngineStatus> _controller =
      StreamController<TtsEngineStatus>.broadcast();

  TtsEngineStatus _current = const TtsEngineStatus.notInstalled();
  Future<void>? _inFlight;

  @override
  TtsEngineStatus get current => _current;

  @override
  Stream<TtsEngineStatus> get status => _controller.stream;

  @override
  Future<void> install() {
    if (_current is TtsEngineReady) return Future<void>.value();
    return _inFlight ??= _install().whenComplete(() => _inFlight = null);
  }

  Future<void> _install() async {
    final String modelDir;
    try {
      modelDir = await _installer.install(
        onInstall: () => _emit(const TtsEngineStatus.extracting()),
      );
    } catch (e, st) {
      AppLogger.error(
        'Phonon voice assets failed to install',
        tag: 'PhononTtsService',
        error: e,
        stackTrace: st,
      );
      _emit(
        TtsEngineStatus.failed(
          StorageFailure('voice assets failed to install', e),
        ),
      );
      return;
    }
    try {
      _emit(const TtsEngineStatus.loading());
      await _engine.load(modelDir: modelDir);
      AppLogger.info('Phonon voice ready', tag: 'PhononTtsService');
      _emit(const TtsEngineStatus.ready());
    } catch (e, st) {
      AppLogger.error(
        'Phonon voice failed to load',
        tag: 'PhononTtsService',
        error: e,
        stackTrace: st,
      );
      _emit(TtsEngineStatus.failed(TtsFailure('voice load failed', e)));
    }
  }

  void _emit(TtsEngineStatus status) {
    _current = status;
    if (!_controller.isClosed) _controller.add(status);
  }

  Future<void> dispose() => _controller.close();
}
