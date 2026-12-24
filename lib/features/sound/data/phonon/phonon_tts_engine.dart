import 'package:phonon_flutter/phonon_flutter.dart';

import 'phonon_voices.dart';

/// The on-device Phonon engine, as the sound feature uses it: one loaded
/// model that speaks one utterance at a time.
///
/// Implemented by [PhononRuntimeEngine] over the plugin's [PhononTTS];
/// tests drive a fake.
abstract interface class PhononTtsEngine {
  /// Whether the model is loaded and ready to synthesize.
  bool get isLoaded;

  /// Loads the model from [modelDir], ready to speak English with Trevor.
  Future<void> load({required String modelDir});

  /// Normalizes text as [language] from the next utterance on.
  Future<void> setLanguage(PhononLanguage language);

  /// Speaks in [voice] (one of the installed voices) from the next utterance.
  Future<void> setVoice(String voice);

  /// Synthesizes [text] into 24 kHz mono samples.
  Future<TTSResult> synthesize(String text);

  /// Stops any utterance and frees the model.
  Future<void> dispose();
}

/// [PhononTtsEngine] over [PhononTTS], the runtime that loads the bundled
/// model in a background isolate (CPU on Android, Core ML on iOS/macOS).
class PhononRuntimeEngine implements PhononTtsEngine {
  PhononRuntimeEngine({PhononTTS Function()? create})
    : _create = create ?? PhononTTS.new;

  final PhononTTS Function() _create;
  PhononTTS? _tts;

  @override
  bool get isLoaded => _tts?.isInitialized ?? false;

  @override
  Future<void> load({required String modelDir}) async {
    final PhononTTS? previous = _tts;
    _tts = null;
    await previous?.dispose();
    final PhononTTS tts = _create();
    try {
      await tts.initialize(
        modelDir: modelDir,
        language: PhononLanguage.english,
        voice: phononEnglishVoiceName,
        downloadVoice: false,
      );
    } catch (_) {
      await tts.dispose();
      rethrow;
    }
    _tts = tts;
  }

  @override
  Future<void> setLanguage(PhononLanguage language) async =>
      _requireTts().setLanguage(language);

  @override
  Future<void> setVoice(String voice) async => _requireTts().setVoice(voice);

  @override
  Future<TTSResult> synthesize(String text) async =>
      _requireTts().synthesize(text);

  @override
  Future<void> dispose() async {
    final PhononTTS? tts = _tts;
    _tts = null;
    await tts?.dispose();
  }

  PhononTTS _requireTts() {
    final PhononTTS? tts = _tts;
    if (tts == null) throw StateError('PhononTTS is not loaded');
    return tts;
  }
}
