import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../models/performance/speech_timeline.dart';
import '../../utils/logger.dart';
import 'speech_analyzer.dart';
import 'wav_amplitude_extractor.dart';
import 'wav_pcm.dart';

/// Service for extracting audio amplitudes for avatar mouth animation
/// Extracted from ChatCubit to follow single responsibility principle
class AudioAmplitudeService {
  AudioAmplitudeService({WavAmplitudeExtractor? extractor})
    : _extractor = extractor ?? const WavAmplitudeExtractor();

  final WavAmplitudeExtractor _extractor;

  /// 40 fps amplitudes, one value per 25 ms window.
  static const Duration frameDuration = Duration(milliseconds: 25);

  /// Extract amplitudes from audio file for smooth mouth animation
  ///
  /// Returns a list of amplitude values (0-100) representing audio intensity
  /// over time, one per 25 ms frame of the TTS WAV file, parsed in pure Dart.
  /// Never throws: a non-WAV or unreadable file is logged and gives default
  /// amplitudes, so the mouth still moves.
  Future<List<int>> extractAmplitudes(String audioPath) async {
    try {
      final Uint8List wavBytes = await File(audioPath).readAsBytes();
      final List<int> amplitudes = _extractor.extract(wavBytes);
      AppLogger.debug(
        'Extracted ${amplitudes.length} amplitudes from WAV $audioPath',
        tag: 'AudioAmplitude',
      );
      return amplitudes;
    } catch (e) {
      AppLogger.error(
        'Failed to extract amplitudes from $audioPath',
        tag: 'AudioAmplitude',
        error: e,
      );
      // Return default amplitudes for smooth animation
      return List<int>.filled(50, 15);
    }
  }

  /// Viseme spans and prosody marks of a TTS WAV file. [text] is the
  /// sentence that was synthesised, in [language] (`en`, `fr` or a locale
  /// tag): it is aligned to the audio for the viseme labels when it matches.
  /// The decode and analysis run off the UI isolate. Never throws: null
  /// (logged) for a non-WAV path or any error, so the caller falls back to
  /// the amplitude timeline.
  Future<SpeechTimeline?> analyzeSpeech(
    String audioPath, {
    String? text,
    String language = 'en',
  }) async {
    if (!audioPath.toLowerCase().endsWith('.wav')) {
      return null;
    }
    try {
      final Uint8List wavBytes = await File(audioPath).readAsBytes();
      final SpeechTimeline timeline = await _analyzeInIsolate(
        wavBytes,
        text,
        language,
      );
      AppLogger.debug(
        'Analysed ${timeline.visemes.length} viseme spans and '
        '${timeline.marks.length} prosody marks for $audioPath',
        tag: 'AudioAmplitude',
      );
      return timeline;
    } catch (e) {
      AppLogger.error(
        'Speech analysis failed for $audioPath',
        tag: 'AudioAmplitude',
        error: e,
      );
      return null;
    }
  }

  /// Static so the isolate closure captures only the bytes, the text and
  /// the language (never this service).
  static Future<SpeechTimeline> _analyzeInIsolate(
    Uint8List wavBytes,
    String? text,
    String language,
  ) => Isolate.run<SpeechTimeline>(
    () => const SpeechAnalyzer().analyze(
      WavPcm.decode(wavBytes),
      text: text,
      language: language,
    ),
    debugName: 'speech_analyzer',
  );
}
