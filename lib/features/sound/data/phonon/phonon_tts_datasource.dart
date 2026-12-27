import 'dart:io';

import 'package:phonon_flutter/phonon_flutter.dart';

import '../../../../core/models/voice_effect.dart';
import '../../domain/services/tts_synthesizer.dart';
import '../datasources/tts_scratch_files.dart';
import 'phonon_tts_engine.dart';
import 'phonon_voices.dart';

/// Phonon is not loaded yet (assets installing, or the load failed).
class TtsEngineNotReadyException implements Exception {
  const TtsEngineNotReadyException();

  @override
  String toString() => 'TtsEngineNotReadyException';
}

/// Phonon has no voice for this language in the app.
class TtsLanguageUnsupportedException implements Exception {
  const TtsLanguageUnsupportedException(this.language);

  final String language;

  @override
  String toString() => 'TtsLanguageUnsupportedException($language)';
}

/// [TtsSynthesizer] on the on-device Phonon engine: English with Trevor
/// (Phonon's English normalization), French with Marius (French
/// normalization). [VoiceEffect] is accepted and ignored (the TTS queue
/// post-processes the WAV through `VoiceEffectsService`).
class PhononTtsDatasource implements TtsSynthesizer {
  PhononTtsDatasource({
    required PhononTtsEngine engine,
    Future<String> Function()? outputPath,
  }) : _engine = engine,
       _outputPath = outputPath ?? TtsScratchFiles.newWavPath;

  final PhononTtsEngine _engine;
  final Future<String> Function() _outputPath;

  /// Languages the app speaks here (the chat's `language`, e.g. `fr`).
  static bool supports(String language) =>
      _code(language) == 'fr' || _code(language) == 'en';

  static String _code(String language) =>
      language.toLowerCase().split(RegExp('[-_]')).first;

  static ({PhononLanguage language, String voice}) _voiceOf(String language) =>
      switch (_code(language)) {
        'fr' => (language: PhononLanguage.french, voice: phononFrenchVoiceName),
        'en' => (
          language: PhononLanguage.english,
          voice: phononEnglishVoiceName,
        ),
        _ => throw TtsLanguageUnsupportedException(language),
      };

  @override
  Future<String> synthesize({
    required String text,
    required String language,
    required VoiceEffect voiceEffect,
  }) async {
    if (!_engine.isLoaded) {
      throw const TtsEngineNotReadyException();
    }
    final ({PhononLanguage language, String voice}) voice = _voiceOf(language);
    TtsScratchFiles.ensureSweeping();
    final String path = await _outputPath();
    try {
      await _engine.setLanguage(voice.language);
      await _engine.setVoice(voice.voice);
      final TTSResult result = await _engine.synthesize(text);
      await File(path).writeAsBytes(result.toWavBytes(), flush: true);
      return path;
    } catch (_) {
      // Nobody will learn this path: nothing may stay behind it.
      await delete(path);
      rethrow;
    }
  }

  @override
  Future<void> delete(String path) => TtsScratchFiles.delete(path);
}
