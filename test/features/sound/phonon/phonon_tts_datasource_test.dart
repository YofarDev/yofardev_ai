import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/audio/wav_pcm.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_datasource.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_voices.dart';

import 'phonon_test_fakes.dart';

void main() {
  late FakePhononTtsEngine engine;
  late Directory tmp;
  late String outputPath;
  late PhononTtsDatasource subject;

  setUp(() {
    engine = FakePhononTtsEngine(loaded: true);
    tmp = Directory.systemTemp.createTempSync('phonon_datasource_test');
    outputPath = '${tmp.path}/1700000000000.wav';
    subject = PhononTtsDatasource(
      engine: engine,
      outputPath: () async => outputPath,
    );
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<String> say(String language) => subject.synthesize(
    text: 'Bonjour',
    language: language,
    voiceEffect: VoiceEffect.none,
  );

  test('is a TtsSynthesizer', () {
    expect(subject, isA<Object>());
  });

  test('French sets French normalization and Marius', () async {
    final String path = await say('fr');

    expect(path, outputPath);
    expect(engine.calls, hasLength(1));
    final SynthesisRequest call = engine.calls.single;
    expect(call.text, 'Bonjour');
    expect(call.language, PhononLanguage.french);
    expect(call.voice, phononFrenchVoiceName);
    expect(engine.language, PhononLanguage.french);
    expect(engine.voice, 'Marius');
  });

  test('English (any region) sets English normalization and Trevor', () async {
    await say('en');
    await say('en-US');

    expect(engine.calls, hasLength(2));
    for (final SynthesisRequest call in engine.calls) {
      expect(call.language, PhononLanguage.english);
      expect(call.voice, phononEnglishVoiceName);
    }
    expect(engine.voice, 'Trevor');
  });

  test('writes the 24 kHz mono WAV result to the scratch path', () async {
    await say('en');

    final List<int> bytes = File(outputPath).readAsBytesSync();
    expect(bytes, hasLength(44 + 3 * 2));
    final WavPcm pcm = WavPcm.decode(File(outputPath).readAsBytesSync());
    expect(pcm.sampleRate, 24000);
    expect(pcm.samples, hasLength(3));
  });

  test('a language without a Phonon voice throws', () async {
    await expectLater(
      say('de'),
      throwsA(isA<TtsLanguageUnsupportedException>()),
    );
    expect(engine.calls, isEmpty);
  });

  test('throws TtsEngineNotReadyException until the engine loads', () async {
    final PhononTtsDatasource notReady = PhononTtsDatasource(
      engine: FakePhononTtsEngine(),
      outputPath: () async => '/tmp/x.wav',
    );

    await expectLater(
      notReady.synthesize(
        text: 'Hi',
        language: 'en',
        voiceEffect: VoiceEffect.none,
      ),
      throwsA(isA<TtsEngineNotReadyException>()),
    );
  });

  test('delete removes the scratch WAV', () async {
    await say('en');
    expect(File(outputPath).existsSync(), isTrue);

    await subject.delete(outputPath);

    expect(File(outputPath).existsSync(), isFalse);
  });

  test('supports only French and English', () {
    expect(PhononTtsDatasource.supports('fr'), isTrue);
    expect(PhononTtsDatasource.supports('fr_FR'), isTrue);
    expect(PhononTtsDatasource.supports('EN'), isTrue);
    expect(PhononTtsDatasource.supports('es'), isFalse);
  });

  test('the bundled voices are the catalog entries the app names', () {
    expect(PhononVoice.byId(phononEnglishVoiceId)!.name, 'Trevor');
    expect(PhononVoice.byId(phononFrenchVoiceId)!.name, 'Marius');
    expect(
      bundledPhononVoices().map((PhononVoice v) => v.name),
      containsAll(<String>['Trevor', 'Marius']),
    );
  });
}
