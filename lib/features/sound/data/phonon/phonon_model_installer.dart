import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:phonon_flutter/phonon_flutter.dart';

import 'phonon_voices.dart';

/// The bundled Phonon assets are not in the app (`scripts/fphonon.sh` was
/// not run before the build).
class PhononAssetsMissing implements Exception {
  const PhononAssetsMissing(this.asset);

  /// The Flutter asset key that is missing.
  final String asset;

  @override
  String toString() =>
      'Phonon voice assets missing ($asset): run scripts/fphonon.sh before '
      'building';
}

/// Installs the bundled Phonon model into a writable folder and returns it.
abstract interface class PhononModelInstaller {
  /// Resolves the folder this platform loads its model from.
  ///
  /// [onInstall] is called once before files are copied or unpacked into the
  /// app's cache; a folder that is already installed resolves without it.
  Future<String> install({void Function()? onInstall});
}

/// [PhononModelInstaller] over the assets bundled in the app: the q8
/// checkpoint and its voices (`assets/phonon/`) on Android and Linux, the
/// exported Core ML bundle (`assets/phonon_coreml/`) on iOS and macOS.
///
/// The weights are gitignored and placed by `scripts/fphonon.sh`. On
/// Android/Linux the checkpoint and the voice files are copied into the
/// plugin's cache folder once (a file already there at the expected size is
/// kept); on iOS/macOS [PhononModelManager.coreMLPath] copies the bundle.
class BundledPhononModelInstaller implements PhononModelInstaller {
  BundledPhononModelInstaller({
    PhononModelManager? models,
    Future<Set<String>> Function()? assetKeys,
    Future<ByteData> Function(String key)? loadAsset,
    Future<Directory> Function()? supportDirectory,
    bool Function()? applePlatform,
  }) : _models = models ?? PhononModelManager.instance,
       _assetKeys = assetKeys ?? _defaultAssetKeys,
       _loadAsset = loadAsset ?? _defaultLoadAsset,
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _applePlatform = applePlatform ?? _defaultApplePlatform;

  static const String checkpointAssetDir = 'assets/phonon';
  static const String coreMLAssetDir = 'assets/phonon_coreml';

  final PhononModelManager _models;
  final Future<Set<String>> Function() _assetKeys;
  final Future<ByteData> Function(String key) _loadAsset;
  final Future<Directory> Function() _supportDirectory;
  final bool Function() _applePlatform;

  @override
  Future<String> install({void Function()? onInstall}) async {
    final Set<String> assets = await _assetKeys();
    if (_applePlatform()) {
      return _installCoreML(assets, onInstall);
    }
    return _installCheckpoint(assets, onInstall);
  }

  Future<String> _installCoreML(
    Set<String> assets,
    void Function()? onInstall,
  ) async {
    const String manifestKey = '$coreMLAssetDir/bundle.json';
    if (!assets.contains(manifestKey)) {
      throw const PhononAssetsMissing(manifestKey);
    }
    if (!await _coreMLInstalled(manifestKey)) {
      onInstall?.call();
    }
    return _models.coreMLPath(assetDir: coreMLAssetDir);
  }

  /// Whether the bundle of the manifest's `built` stamp is already installed
  /// (its marker file is written by [PhononModelManager.installCoreMLBundle]).
  Future<bool> _coreMLInstalled(String manifestKey) async {
    try {
      final String raw = utf8.decode(_bytesOf(await _loadAsset(manifestKey)));
      final Map<String, dynamic> manifest =
          json.decode(raw) as Map<String, dynamic>;
      final Object? built = manifest['built'];
      final String builtName = built == null ? 'bundle' : built.toString();
      final Directory support = await _supportDirectory();
      final File marker = File(
        '${support.path}/${PhononModelManager.cacheRootDirName}/coreml/'
        '$builtName/${PhononModelManager.coreMLMarker}',
      );
      return await marker.exists() && await marker.readAsString() == 'ok';
    } on Exception {
      return false;
    }
  }

  Future<String> _installCheckpoint(
    Set<String> assets,
    void Function()? onInstall,
  ) async {
    final List<_AssetFile> files = _checkpointFiles();
    for (final _AssetFile file in files) {
      if (!assets.contains(file.asset)) {
        throw PhononAssetsMissing(file.asset);
      }
    }
    const PhononModel model = PhononModel.multilingual40m;
    final Directory support = await _supportDirectory();
    final Directory dir = Directory(
      '${support.path}/${PhononModelManager.cacheRootDirName}/'
      '${model.id}_${model.revision}',
    );
    await dir.create(recursive: true);
    final List<_AssetFile> missing = <_AssetFile>[];
    for (final _AssetFile file in files) {
      final File target = File('${dir.path}/${file.relativePath}');
      if (await target.exists() && await target.length() == file.bytes) {
        continue;
      }
      missing.add(file);
    }
    if (missing.isEmpty) return dir.path;
    onInstall?.call();
    for (final _AssetFile file in missing) {
      final File target = File('${dir.path}/${file.relativePath}');
      await target.parent.create(recursive: true);
      final ByteData data = await _loadAsset(file.asset);
      final File temp = File('${target.path}.tmp');
      await temp.writeAsBytes(_bytesOf(data), flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await temp.rename(target.path);
    }
    return dir.path;
  }

  static List<_AssetFile> _checkpointFiles() {
    const PhononModel model = PhononModel.multilingual40m;
    final List<_AssetFile> files = <_AssetFile>[
      for (final PhononModelFile file in model.files)
        _AssetFile(
          asset: '$checkpointAssetDir/${file.path}',
          relativePath: file.path,
          bytes: file.bytes,
        ),
    ];
    for (final PhononVoice voice in bundledPhononVoices()) {
      final String relativePath = 'voices/${voice.name}.safetensors';
      files.add(
        _AssetFile(
          asset: '$checkpointAssetDir/$relativePath',
          relativePath: relativePath,
          bytes: voice.bytes,
        ),
      );
    }
    return files;
  }

  static Future<Set<String>> _defaultAssetKeys() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
      rootBundle,
    );
    return manifest.listAssets().toSet();
  }

  static Future<ByteData> _defaultLoadAsset(String key) => rootBundle.load(key);

  static bool _defaultApplePlatform() => Platform.isIOS || Platform.isMacOS;

  static Uint8List _bytesOf(ByteData data) =>
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// One bundled file and where the runtime expects it.
class _AssetFile {
  const _AssetFile({
    required this.asset,
    required this.relativePath,
    required this.bytes,
  });

  /// Flutter asset key.
  final String asset;

  /// Path relative to the model folder.
  final String relativePath;

  /// Expected size in bytes.
  final int bytes;
}
