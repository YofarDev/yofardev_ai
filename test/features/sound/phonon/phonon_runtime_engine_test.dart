import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_tts_engine.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_voices.dart';

class _FakePhononTts extends Fake implements PhononTTS {
  bool initialized = false;
  bool disposed = false;
  String? modelDir;
  @override
  PhononLanguage get language => PhononLanguage.english;
  @override
  String get voice => '';
  PhononLanguage? initLanguage;
  String? initVoice;
  bool? downloadVoice;
  PhononLanguage? setLanguageValue;
  String? setVoiceValue;
  String? synthesized;

  @override
  bool get isInitialized => initialized;

  @override
  Future<void> initialize({
    required String modelDir,
    PhononLanguage language = PhononLanguage.english,
    String? voice,
    bool downloadVoice = true,
  }) async {
    this.modelDir = modelDir;
    initLanguage = language;
    initVoice = voice;
    this.downloadVoice = downloadVoice;
    initialized = true;
  }

  @override
  Future<void> setLanguage(PhononLanguage language) async {
    setLanguageValue = language;
  }

  @override
  Future<void> setVoice(String voice) async {
    setVoiceValue = voice;
  }

  @override
  Future<TTSResult> synthesize(String text) async {
    synthesized = text;
    return TTSResult(
      audioData: Float32List.fromList(<double>[0.5]),
      sampleRate: 24000,
    );
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    initialized = false;
  }
}

class _FailingPhononTts extends _FakePhononTts {
  @override
  Future<void> initialize({
    required String modelDir,
    PhononLanguage language = PhononLanguage.english,
    String? voice,
    bool downloadVoice = true,
  }) async {
    throw PhononException('load failed');
  }
}

void main() {
  test('load initializes PhononTTS with Trevor, no catalog download', () async {
    final _FakePhononTts tts = _FakePhononTts();
    final PhononRuntimeEngine engine = PhononRuntimeEngine(create: () => tts);
    expect(engine.isLoaded, isFalse);

    await engine.load(modelDir: '/models/phonon');

    expect(engine.isLoaded, isTrue);
    expect(tts.modelDir, '/models/phonon');
    expect(tts.initLanguage, PhononLanguage.english);
    expect(tts.initVoice, phononEnglishVoiceName);
    expect(tts.downloadVoice, isFalse);
  });

  test('delegates language, voice and synthesis, then disposes', () async {
    final _FakePhononTts tts = _FakePhononTts();
    final PhononRuntimeEngine engine = PhononRuntimeEngine(create: () => tts);
    await engine.load(modelDir: '/models/phonon');

    await engine.setLanguage(PhononLanguage.french);
    await engine.setVoice(phononFrenchVoiceName);
    final TTSResult result = await engine.synthesize('Bonjour');

    expect(tts.setLanguageValue, PhononLanguage.french);
    expect(tts.setVoiceValue, phononFrenchVoiceName);
    expect(tts.synthesized, 'Bonjour');
    expect(result.audioData, <double>[0.5]);
    expect(result.sampleRate, 24000);

    await engine.dispose();
    expect(tts.disposed, isTrue);
    expect(engine.isLoaded, isFalse);
  });

  test(
    'a failed load disposes the runtime and leaves the engine unloaded',
    () async {
      final _FailingPhononTts tts = _FailingPhononTts();
      final PhononRuntimeEngine engine = PhononRuntimeEngine(create: () => tts);

      await expectLater(
        engine.load(modelDir: '/models/phonon'),
        throwsA(isA<PhononException>()),
      );

      expect(tts.disposed, isTrue);
      expect(engine.isLoaded, isFalse);
    },
  );

  test('speaking before load throws StateError', () async {
    final PhononRuntimeEngine engine = PhononRuntimeEngine(
      create: _FakePhononTts.new,
    );

    await expectLater(engine.synthesize('Hi'), throwsStateError);
    await expectLater(
      engine.setLanguage(PhononLanguage.english),
      throwsStateError,
    );
    await expectLater(engine.setVoice('Trevor'), throwsStateError);
  });

  test('loading again replaces the previous runtime', () async {
    final _FakePhononTts first = _FakePhononTts();
    final _FakePhononTts second = _FakePhononTts();
    final List<_FakePhononTts> created = <_FakePhononTts>[first, second];
    int next = 0;
    final PhononRuntimeEngine engine = PhononRuntimeEngine(
      create: () => created[next++],
    );

    await engine.load(modelDir: '/one');
    await engine.load(modelDir: '/two');

    expect(first.disposed, isTrue);
    expect(second.disposed, isFalse);
    expect(second.modelDir, '/two');
  });
}
