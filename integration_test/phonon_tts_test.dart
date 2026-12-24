// Phonon on the real engine: install the bundled model from the app's assets,
// load it, synthesize French (Marius) and English (Trevor), and feed each WAV
// to the lip-sync analysis the playback uses.
//
//   flutter test integration_test/phonon_tts_test.dart -d macos
//
// Not in fverify.sh (native engine, bundled model assets required).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yofardev_ai/core/models/performance/speech_timeline.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/audio/audio_amplitude_service.dart';
import 'package:yofardev_ai/core/services/audio/wav_pcm.dart';
import 'package:yofardev_ai/core/utils/logger.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_model_installer.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_datasource.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_engine.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_service.dart';
import 'package:yofardev_ai/features/sound/domain/tts_engine_status.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Phonon speaks French and English into lip-sync-ready WAVs', (
    WidgetTester tester,
  ) async {
    final PhononRuntimeEngine engine = PhononRuntimeEngine();
    final PhononTtsService service = PhononTtsService(
      installer: BundledPhononModelInstaller(),
      engine: engine,
    );

    await tester.runAsync(() async {
      final Stopwatch install = Stopwatch()..start();
      await service.install();
      AppLogger.info(
        'Phonon install + load: ${install.elapsedMilliseconds} ms',
        tag: 'PhononTtsTest',
      );
      expect(service.current, const TtsEngineStatus.ready());

      final PhononTtsDatasource datasource = PhononTtsDatasource(
        engine: engine,
      );
      final AudioAmplitudeService analysis = AudioAmplitudeService();
      const Map<String, String> sentences = <String, String>{
        'fr': 'Bonjour ! Je suis ravi de te parler aujourd’hui.',
        'en': 'Hello! It is lovely to talk with you today.',
      };
      for (final MapEntry<String, String> sentence in sentences.entries) {
        final Stopwatch synth = Stopwatch()..start();
        final String path = await datasource.synthesize(
          text: sentence.value,
          language: sentence.key,
          voiceEffect: VoiceEffect.none,
        );
        final int elapsed = synth.elapsedMilliseconds;

        final WavPcm pcm = WavPcm.decode(
          Uint8List.fromList(await File(path).readAsBytes()),
        );
        expect(pcm.sampleRate, 24000);
        expect(pcm.duration, greaterThan(const Duration(milliseconds: 1500)));
        expect(pcm.duration, lessThan(const Duration(seconds: 12)));

        final List<int> amplitudes = await analysis.extractAmplitudes(path);
        expect(amplitudes.length, greaterThan(40));
        expect(
          amplitudes.reduce((int a, int b) => a > b ? a : b),
          greaterThan(5),
        );

        final SpeechTimeline? timeline = await analysis.analyzeSpeech(
          path,
          text: sentence.value,
          language: sentence.key,
        );
        expect(timeline, isNotNull);
        expect(timeline!.visemes, isNotEmpty);

        AppLogger.info(
          '${sentence.key}: ${pcm.duration.inMilliseconds} ms of audio in '
          '$elapsed ms, ${amplitudes.length} amplitude frames, '
          '${timeline.visemes.length} viseme spans → $path',
          tag: 'PhononTtsTest',
        );
        // Kept for a listen; the app's sweeper removes stale WAVs.
      }
    });
    await service.dispose();
    await engine.dispose();
  });
}
