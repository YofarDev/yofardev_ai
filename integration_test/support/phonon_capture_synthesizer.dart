import 'dart:async';
import 'dart:io';

import 'package:yofardev_ai/core/di/service_locator.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_datasource.dart';
import 'package:yofardev_ai/features/sound/sound.dart';

/// A [TtsSynthesizer] that speaks with the app's real bundled voice (Phonon,
/// Trevor in English, Marius in French) and keeps a copy of every WAV for the
/// capture's mux, so the showcase speaks with the production engine while
/// `film_capture_test` still gets its audio list.
///
/// [ensureReady] waits for the engine the app booted with to finish loading
/// the model bundled in the app's assets.
class PhononCaptureSynthesizer implements TtsSynthesizer {
  PhononCaptureSynthesizer(this.keep);

  /// The harness's audio dir; copies land as `NN.wav` in synthesis order.
  final Directory keep;

  final List<({String text, String file})> spoken =
      <({String text, String file})>[];

  int _n = 0;

  /// Waits until the engine the DI registered is ready (bootstrapApp starts
  /// the install; the model is bundled, so this is a local copy and load).
  Future<void> ensureReady({
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final Stopwatch sw = Stopwatch()..start();
    while (sw.elapsed < timeout) {
      final TtsEngineStatus status = getIt<TtsEngineStatusService>().current;
      if (status is TtsEngineReady) {
        return;
      }
      if (status is TtsEngineFailed) {
        throw StateError('PhononCaptureSynthesizer: engine failed: $status');
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw TimeoutException(
      'PhononCaptureSynthesizer: engine never became '
      'ready (last: ${getIt<TtsEngineStatusService>().current})',
    );
  }

  @override
  Future<String> synthesize({
    required String text,
    required String language,
    required VoiceEffect voiceEffect,
  }) async {
    await ensureReady();
    final String path = await getIt<PhononTtsDatasource>().synthesize(
      text: text,
      language: language,
      voiceEffect: voiceEffect,
    );
    final String copy = '${keep.path}/${_n.toString().padLeft(2, '0')}.wav';
    _n++;
    await File(path).copy(copy);
    spoken.add((text: text, file: copy));
    if (voiceEffect != VoiceEffect.none) {
      unawaited(_keepEffect(path, copy));
    }
    return path;
  }

  /// The queue writes the costume's processed copy (`<name>_fx.wav`, what
  /// actually plays) next to [path] after this returns: keep it beside
  /// [copy] too, so the film's mix plays the voice the app played.
  Future<void> _keepEffect(String path, String copy) async {
    final String stem = path.endsWith('.wav')
        ? path.substring(0, path.length - 4)
        : path;
    final File fx = File('${stem}_fx.wav');
    for (int i = 0; i < 300; i++) {
      if (fx.existsSync() && fx.lengthSync() > 44) {
        // let the write finish
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await fx.copy('${copy.substring(0, copy.length - 4)}_fx.wav');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  @override
  Future<void> delete(String path) => getIt<PhononTtsDatasource>().delete(path);
}
