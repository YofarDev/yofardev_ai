// Speaks one French sentence with the app's voice and writes it dry and with
// every costume effect, to tune `voice_fx.dart` by ear:
//
//   PHONON_TEST_DYLIB=<libPhononCore.dylib> PHONON_TEST_MODEL_DIR=<model> \
//   VOICE_SAMPLES=<folder> flutter test tool/voice_samples_test.dart
//
// The model is the Core ML bundle (`assets/phonon_coreml`) and the library is
// in the macOS framework of the phonon_flutter package. A
// folder that already holds dry.wav is not spoken again.
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
// ignore: implementation_imports
import 'package:phonon_flutter/src/bindings.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/audio/voice_fx/voice_fx.dart';
import 'package:yofardev_ai/core/services/audio/wav_pcm.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_voices.dart';

const String _text =
    'Bonjour, je suis content de te retrouver. Il fait nuit, le feu est '
    'encore chaud, et nous avons tout le temps de parler.';

void main() {
  final Map<String, String> env = Platform.environment;
  final String? folder = env['VOICE_SAMPLES'];

  test(
    'voice samples',
    () async {
      final File dry = File('$folder/dry.wav');
      if (!dry.existsSync()) {
        // ignore: invalid_use_of_visible_for_testing_member
        PttsBindings.overrideLibrary = DynamicLibrary.open(
          env['PHONON_TEST_DYLIB']!,
        );
        final PhononTTS tts = PhononTTS(threads: 2);
        await tts.initialize(
          modelDir: env['PHONON_TEST_MODEL_DIR']!,
          language: PhononLanguage.french,
          voice: phononFrenchVoiceName,
          downloadVoice: false,
        );
        await dry.writeAsBytes((await tts.synthesize(_text)).toWavBytes());
        await tts.dispose();
      }
      final WavPcm pcm = WavPcm.decode(
        Uint8List.fromList(dry.readAsBytesSync()),
      );
      for (final VoiceEffect effect in VoiceEffect.values) {
        final Stopwatch watch = Stopwatch()..start();
        final Float32List out = VoiceFx.process(
          pcm.samples,
          pcm.sampleRate,
          effect,
        );
        // ignore: avoid_print
        print(
          '${effect.name}: ${watch.elapsedMilliseconds} ms for '
          '${pcm.duration.inMilliseconds} ms of voice',
        );
        await File('$folder/${effect.name}.wav').writeAsBytes(
          WavPcm(sampleRate: pcm.sampleRate, samples: out).encodePcm16(),
        );
      }
    },
    skip: folder == null ? 'set VOICE_SAMPLES' : null,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
