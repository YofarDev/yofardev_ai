import 'dart:async';
import 'dart:typed_data';

import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_model_installer.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_engine.dart';

/// One synthesize call as the fake engine saw it.
class SynthesisRequest {
  const SynthesisRequest({
    required this.text,
    required this.language,
    required this.voice,
  });

  final String text;
  final PhononLanguage language;
  final String voice;
}

/// A [PhononTtsEngine] a test drives by hand.
class FakePhononTtsEngine implements PhononTtsEngine {
  FakePhononTtsEngine({
    this.loadError,
    this.synthesizeError,
    bool loaded = false,
    Float32List? samples,
  }) : _loaded = loaded,
       _samples = samples ?? Float32List.fromList(<double>[0.1, -0.2, 0.3]);

  final Object? loadError;
  final Object? synthesizeError;
  final Float32List _samples;
  bool _loaded;
  int loads = 0;
  int disposes = 0;
  String? loadedDir;
  PhononLanguage? language;
  String? voice;
  final List<SynthesisRequest> calls = <SynthesisRequest>[];

  @override
  bool get isLoaded => _loaded;

  @override
  Future<void> load({required String modelDir}) async {
    loads++;
    final Object? failure = loadError;
    if (failure != null) throw failure;
    loadedDir = modelDir;
    _loaded = true;
  }

  @override
  Future<void> setLanguage(PhononLanguage language) async {
    this.language = language;
  }

  @override
  Future<void> setVoice(String voice) async {
    this.voice = voice;
  }

  @override
  Future<TTSResult> synthesize(String text) async {
    final Object? failure = synthesizeError;
    if (failure != null) throw failure;
    final String? currentVoice = voice;
    final PhononLanguage? currentLanguage = language;
    if (currentVoice == null || currentLanguage == null) {
      throw StateError('No language or voice set');
    }
    calls.add(
      SynthesisRequest(
        text: text,
        language: currentLanguage,
        voice: currentVoice,
      ),
    );
    return TTSResult(audioData: _samples, sampleRate: 24000);
  }

  @override
  Future<void> dispose() async {
    disposes++;
    _loaded = false;
  }
}

/// A [PhononModelInstaller] over a fixed folder, counting installs.
class FakePhononModelInstaller implements PhononModelInstaller {
  FakePhononModelInstaller({
    this.error,
    this.copies = true,
    this.modelDir = '/models/phonon',
  });

  final Object? error;

  /// Whether [install] reports a copy through `onInstall`.
  final bool copies;
  final String modelDir;
  int installs = 0;

  /// When set, [install] waits for it (holds an install in flight).
  Completer<void>? gate;

  @override
  Future<String> install({void Function()? onInstall}) async {
    installs++;
    final Completer<void>? wait = gate;
    if (wait != null) await wait.future;
    final Object? failure = error;
    if (failure != null) throw failure;
    if (copies) onInstall?.call();
    return modelDir;
  }
}
