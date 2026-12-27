import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/sound/data/datasources/tts_scratch_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TtsScratchFiles.delete', () {
    late Directory tempDir;

    setUp(
      () => tempDir = Directory.systemTemp.createTempSync('tts_scratch_test'),
    );

    tearDown(() => tempDir.deleteSync(recursive: true));

    File touch(String name) =>
        File('${tempDir.path}/$name')..writeAsBytesSync(<int>[1]);

    test('a played voice-effect copy takes its dry WAV with it', () async {
      final File dry = touch('1730000000000.wav');
      final File processed = touch('1730000000000_fx.wav');

      await TtsScratchFiles.delete(processed.path);

      expect(processed.existsSync(), isFalse);
      expect(dry.existsSync(), isFalse);
    });

    test('a voice-effect copy whose dry WAV is gone still goes', () async {
      final File processed = touch('1730000000000_fx.wav');

      await TtsScratchFiles.delete(processed.path);

      expect(processed.existsSync(), isFalse);
    });

    test('a plain WAV goes alone', () async {
      final File played = touch('1730000000000.wav');
      final File other = touch('1730000000001.wav');

      await TtsScratchFiles.delete(played.path);

      expect(played.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });
  });

  group('TtsScratchFiles.sweep', () {
    const MethodChannel pathProvider = MethodChannel(
      'plugins.flutter.io/path_provider',
    );
    late Directory tempDir;

    void mockTempDir(Future<Object?> Function(MethodCall)? handler) =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProvider, handler);

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tts_sweep_test');
      mockTempDir((_) async => tempDir.path);
    });

    tearDown(() {
      mockTempDir(null);
      tempDir.deleteSync(recursive: true);
    });

    File touch(String path) => File(path)..writeAsBytesSync(<int>[1]);

    test('takes what an earlier run left, voice-effect copies too', () async {
      final File dry = touch('${tempDir.path}/1730000000000.wav');
      final File copy = touch('${tempDir.path}/1730000000000_fx.wav');
      final File other = touch('${tempDir.path}/holiday.wav');

      await TtsScratchFiles.sweep();

      expect(dry.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });

    test('spares a sentence still waiting, until it is deleted', () async {
      final DateTime later = DateTime.now().add(const Duration(hours: 1));
      final String path = await TtsScratchFiles.newWavPath();
      final File dry = touch(path);
      final File copy = touch(path.replaceFirst('.wav', '_fx.wav'));

      await TtsScratchFiles.sweep(at: later);
      expect(dry.existsSync(), isTrue);
      expect(copy.existsSync(), isTrue);

      await TtsScratchFiles.delete(copy.path);
      touch(path);
      await TtsScratchFiles.sweep(at: later);
      expect(dry.existsSync(), isFalse);
    });
  });
}
