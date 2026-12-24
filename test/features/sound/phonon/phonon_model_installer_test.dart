import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:phonon_flutter/phonon_flutter.dart';
import 'package:yofardev_ai/features/sound/data/phonon/phonon_model_installer.dart';

/// A voice from the catalog with its real size, for building asset sets.
PhononVoice _voice(String name) =>
    PhononVoice.byName(name) ?? (throw StateError('No voice $name'));

/// A model file from the pinned model, for building asset sets.
PhononModelFile _modelFile(String path) => PhononModel.multilingual40m.files
    .firstWhere((PhononModelFile f) => f.path == path);

List<String> _checkpointAssets() => <String>[
  for (final PhononModelFile file in PhononModel.multilingual40m.files)
    '${BundledPhononModelInstaller.checkpointAssetDir}/${file.path}',
  for (final String name in <String>['Trevor', 'Marius'])
    '${BundledPhononModelInstaller.checkpointAssetDir}/voices/$name.safetensors',
];

/// Pre-creates [relativePath] inside [dir] with [bytes] length (sparse).
File _touchSized(Directory dir, String relativePath, int bytes) {
  final File file = File('${dir.path}/$relativePath');
  file.parent.createSync(recursive: true);
  final RandomAccessFile handle = file.openSync(mode: FileMode.write);
  handle.truncateSync(bytes);
  handle.closeSync();
  return file;
}

ByteData _byteData(List<int> bytes) =>
    ByteData.sublistView(Uint8List.fromList(bytes));

class _FakeModelManager implements PhononModelManager {
  _FakeModelManager(this.coreMLDir);

  final String coreMLDir;
  int coreMLCalls = 0;

  @override
  Future<String> coreMLPath({
    String assetDir = PhononModelManager.defaultCoreMLAssetDir,
  }) async {
    coreMLCalls++;
    return coreMLDir;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory support;

  setUp(() {
    support = Directory.systemTemp.createTempSync('phonon_installer_test');
  });

  tearDown(() {
    if (support.existsSync()) support.deleteSync(recursive: true);
  });

  BundledPhononModelInstaller installer({
    required bool apple,
    Set<String>? assets,
    Future<ByteData> Function(String key)? loadAsset,
    String coreMLDir = '/cache/coreml/b1',
    _FakeModelManager? manager,
  }) => BundledPhononModelInstaller(
    models: manager ?? _FakeModelManager(coreMLDir),
    assetKeys: () async => assets ?? _checkpointAssets().toSet(),
    loadAsset: loadAsset ?? (String key) async => _byteData(<int>[1, 2, 3]),
    supportDirectory: () async => support,
    applePlatform: () => apple,
  );

  String checkpointDirPath() {
    const PhononModel model = PhononModel.multilingual40m;
    return '${support.path}/${PhononModelManager.cacheRootDirName}/'
        '${model.id}_${model.revision}';
  }

  group('checkpoint (Android / Linux)', () {
    test('copies the model files and both voices into app support', () async {
      final List<String> loaded = <String>[];
      int installs = 0;
      final BundledPhononModelInstaller subject = installer(
        apple: false,
        loadAsset: (String key) async {
          loaded.add(key);
          return _byteData(<int>[7, 8]);
        },
      );

      final String dir = await subject.install(onInstall: () => installs++);

      expect(dir, checkpointDirPath());
      expect(installs, 1);
      expect(loaded, unorderedEquals(_checkpointAssets()));
      for (final String key in _checkpointAssets()) {
        final String relative = key.substring(
          '${BundledPhononModelInstaller.checkpointAssetDir}/'.length,
        );
        final File installed = File('$dir/$relative');
        expect(installed.existsSync(), isTrue, reason: relative);
        expect(installed.readAsBytesSync(), <int>[7, 8], reason: relative);
      }
      expect(Directory('$dir/voices').existsSync(), isTrue);
    });

    test('keeps files already at the right size and skips onInstall', () async {
      final Directory dir = Directory(checkpointDirPath())
        ..createSync(recursive: true);
      for (final PhononModelFile file in PhononModel.multilingual40m.files) {
        _touchSized(dir, file.path, file.bytes);
      }
      for (final String name in <String>['Trevor', 'Marius']) {
        _touchSized(dir, 'voices/$name.safetensors', _voice(name).bytes);
      }
      final List<String> loaded = <String>[];
      int installs = 0;
      final BundledPhononModelInstaller subject = installer(
        apple: false,
        loadAsset: (String key) async {
          loaded.add(key);
          return _byteData(<int>[1]);
        },
      );

      final String result = await subject.install(onInstall: () => installs++);

      expect(result, checkpointDirPath());
      expect(loaded, isEmpty);
      expect(installs, 0);
    });

    test('replaces a file whose size does not match', () async {
      final Directory dir = Directory(checkpointDirPath())
        ..createSync(recursive: true);
      for (final PhononModelFile file in PhononModel.multilingual40m.files) {
        if (file.path == 'model.q8.gguf') {
          _touchSized(dir, file.path, 10);
        } else {
          _touchSized(dir, file.path, file.bytes);
        }
      }
      for (final String name in <String>['Trevor', 'Marius']) {
        _touchSized(dir, 'voices/$name.safetensors', _voice(name).bytes);
      }
      final List<String> loaded = <String>[];
      int installs = 0;
      final BundledPhononModelInstaller subject = installer(
        apple: false,
        loadAsset: (String key) async {
          loaded.add(key);
          return _byteData(<int>[9, 9]);
        },
      );

      await subject.install(onInstall: () => installs++);

      expect(loaded, <String>[
        '${BundledPhononModelInstaller.checkpointAssetDir}/model.q8.gguf',
      ]);
      expect(installs, 1);
      expect(File('${dir.path}/model.q8.gguf').readAsBytesSync(), <int>[9, 9]);
    });

    test('a missing asset throws PhononAssetsMissing before copying', () async {
      final Set<String> assets = _checkpointAssets().toSet()
        ..remove(
          '${BundledPhononModelInstaller.checkpointAssetDir}/voices/'
          'Marius.safetensors',
        );
      int installs = 0;
      final BundledPhononModelInstaller subject = installer(
        apple: false,
        assets: assets,
      );

      await expectLater(
        subject.install(onInstall: () => installs++),
        throwsA(isA<PhononAssetsMissing>()),
      );
      expect(installs, 0);
      expect(Directory(checkpointDirPath()).existsSync(), isFalse);
    });

    test('the expected file list is what scripts/fphonon.sh installs', () {
      expect(_checkpointAssets(), hasLength(6));
      expect(
        _checkpointAssets().map((String key) => key.split('/').last),
        unorderedEquals(<String>[
          'config.json',
          'default-voice.safetensors',
          'model.q8.gguf',
          'tokenizer.json',
          'Trevor.safetensors',
          'Marius.safetensors',
        ]),
      );
      expect(_voice('Trevor').bytes, _voice('Marius').bytes);
      expect(_modelFile('model.q8.gguf').bytes, greaterThan(0));
    });
  });

  group('Core ML (iOS / macOS)', () {
    String bundleJson({String built = 'b1'}) =>
        jsonEncode(<String, Object>{'built': built, 'files': <Object>[]});

    test('resolves the manager path and reports the first install', () async {
      final _FakeModelManager manager = _FakeModelManager('/cache/coreml/b1');
      final List<String> loaded = <String>[];
      int installs = 0;
      final BundledPhononModelInstaller subject = installer(
        apple: true,
        assets: <String>{'assets/phonon_coreml/bundle.json'},
        manager: manager,
        loadAsset: (String key) async {
          loaded.add(key);
          return _byteData(utf8.encode(bundleJson()));
        },
      );

      final String dir = await subject.install(onInstall: () => installs++);

      expect(dir, '/cache/coreml/b1');
      expect(manager.coreMLCalls, 1);
      expect(installs, 1);
      expect(loaded, <String>['assets/phonon_coreml/bundle.json']);
    });

    test('an installed bundle resolves without onInstall', () async {
      final File marker = File(
        '${support.path}/${PhononModelManager.cacheRootDirName}/coreml/b1/'
        '${PhononModelManager.coreMLMarker}',
      );
      marker.parent.createSync(recursive: true);
      marker.writeAsStringSync('ok');
      int installs = 0;
      final BundledPhononModelInstaller subject = installer(
        apple: true,
        assets: <String>{'assets/phonon_coreml/bundle.json'},
        loadAsset: (String key) async => _byteData(utf8.encode(bundleJson())),
      );

      final String dir = await subject.install(onInstall: () => installs++);

      expect(dir, '/cache/coreml/b1');
      expect(installs, 0);
    });

    test('a missing bundle.json throws PhononAssetsMissing', () async {
      final BundledPhononModelInstaller subject = installer(
        apple: true,
        assets: <String>{},
      );

      await expectLater(subject.install(), throwsA(isA<PhononAssetsMissing>()));
    });
  });
}
