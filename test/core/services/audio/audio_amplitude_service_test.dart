import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/audio/audio_amplitude_service.dart';
import 'package:yofardev_ai/core/services/audio/wav_amplitude_extractor.dart';

import 'wav_amplitude_extractor_test.dart';

void main() {
  group('AudioAmplitudeService.extractAmplitudes', () {
    final AudioAmplitudeService service = AudioAmplitudeService();
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('wav_service_test');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('a WAV file gives one amplitude per 25 ms', () async {
      final Uint8List wav = buildWav(
        sampleRate: 24000,
        channelSamples: <List<double>>[List<double>.filled(24000, 0.5)],
      );
      final File file = File('${tempDir.path}/speech.wav')
        ..writeAsBytesSync(wav);

      final List<int> amplitudes = await service.extractAmplitudes(file.path);

      // RMS of a constant 0.5 signal is 0.5 -> 50.
      expect(amplitudes.length, 40);
      expect(amplitudes.every((int a) => a == 50), isTrue);
    });

    for (final String name in <String>['speech.mp3', 'broken.wav']) {
      test('$name, not a WAV, gives the default amplitudes', () async {
        final File file = File('${tempDir.path}/$name')
          ..writeAsBytesSync(<int>[0, 1, 2, 3]);

        expect(
          await service.extractAmplitudes(file.path),
          List<int>.filled(50, 15),
        );
      });
    }

    test('a missing file gives the default amplitudes', () async {
      expect(
        await service.extractAmplitudes('${tempDir.path}/missing.wav'),
        List<int>.filled(50, 15),
      );
    });

    test('frameDuration is 25 ms (40 fps)', () {
      expect(
        AudioAmplitudeService.frameDuration,
        const Duration(milliseconds: 25),
      );
      const WavAmplitudeExtractor extractor = WavAmplitudeExtractor();
      expect(extractor.framesPerSecond, 40);
    });
  });
}
