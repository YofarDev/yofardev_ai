import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_datasource.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_engine.dart';
import 'package:yofardev_ai/features/sound/domain/services/tts_synthesizer.dart';

import 'phonon/phonon_test_fakes.dart';

void main() {
  test('PhononTtsDatasource satisfies the domain TtsSynthesizer contract', () {
    final TtsSynthesizer synthesizer = PhononTtsDatasource(
      engine: FakePhononTtsEngine(),
    );
    expect(synthesizer, isA<TtsSynthesizer>());
  });

  test('synthesize signature matches the queue call shape', () async {
    // Compile-time contract: the interface exposes exactly what the queue
    // uses. The assignment below fails to compile if the signature drifts.
    final TtsSynthesizer synthesizer = PhononTtsDatasource(
      engine: FakePhononTtsEngine(),
    );
    final Future<String> Function({
      required String text,
      required String language,
      required VoiceEffect voiceEffect,
    })
    synthesize = synthesizer.synthesize;
    expect(synthesize, isNotNull);
  });

  test('the engine adapter satisfies the same contract', () {
    final PhononTtsEngine engine = PhononRuntimeEngine();
    expect(engine.isLoaded, isFalse);
  });
}
