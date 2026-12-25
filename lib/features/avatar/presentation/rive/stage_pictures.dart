import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rive/rive.dart';

import '../../../../core/utils/logger.dart';
import '../../domain/services/stage_life/stage_life_frame.dart';

/// The pictures of `stage.riv` that are not inside the file: a place that has
/// some only takes memory while it is wanted.
///
/// The file names them `<place>-<name>` (`<place>` is the [StagePlace]'s name)
/// and they are bundled in [folder].
class StagePictures {
  StagePictures({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const String folder = 'assets/rive/stage';
  static const String _tag = 'StagePictures';

  /// One transparent pixel: what a picture is replaced with to free it.
  static final Uint8List _nothing = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGBgAAAABQAB'
    'pfZFQAAAAABJRU5ErkJggg==',
  );

  final AssetBundle _bundle;
  final Map<StagePlace, List<ImageAsset>> _places =
      <StagePlace, List<ImageAsset>>{};
  final Set<StagePlace> _loaded = <StagePlace>{};
  Set<StagePlace> _wanted = const <StagePlace>{};
  Future<void> _work = Future<void>.value();
  bool _busy = false;
  bool _disposed = false;

  /// The file's asset loader: keeps the pictures the file only names.
  bool keep(FileAsset asset, Uint8List? bytes) {
    if (asset is! ImageAsset || (bytes != null && bytes.isNotEmpty)) {
      return false;
    }
    final String owner = asset.name.split('-').first;
    for (final StagePlace place in StagePlace.values) {
      if (place.name == owner) {
        _places.putIfAbsent(place, () => <ImageAsset>[]).add(asset);
        return true;
      }
    }
    AppLogger.warning('No place owns the picture ${asset.name}', tag: _tag);
    return false;
  }

  /// Whether [place] can be shown whole.
  bool ready(StagePlace place) =>
      _loaded.contains(place) || !_places.containsKey(place);

  /// Loads the pictures of [places] and frees those of every other place.
  /// Completes when done with what was last asked.
  Future<void> want(Set<StagePlace> places) {
    _wanted = places;
    if (!_busy) {
      _busy = true;
      _work = _settle();
    }
    return _work;
  }

  void dispose() {
    _disposed = true;
    for (final List<ImageAsset> pictures in _places.values) {
      for (final ImageAsset picture in pictures) {
        picture.dispose();
      }
    }
    _places.clear();
  }

  Future<void> _settle() async {
    while (!_disposed) {
      final StagePlace? missing = _places.keys
          .where((StagePlace p) => _wanted.contains(p) && !_loaded.contains(p))
          .firstOrNull;
      if (missing != null) {
        await _load(missing);
        continue;
      }
      final StagePlace? extra = _loaded
          .where((StagePlace p) => !_wanted.contains(p))
          .firstOrNull;
      if (extra == null) {
        _busy = false;
        return;
      }
      _loaded.remove(extra);
      await _free(extra);
    }
  }

  /// One picture at a time, so that no frame waits for all of them.
  Future<void> _load(StagePlace place) async {
    for (final ImageAsset picture in _places[place]!) {
      if (_disposed) {
        return;
      }
      if (!_wanted.contains(place)) {
        return _free(place);
      }
      try {
        final ByteData data = await _bundle.load(
          '$folder/${picture.name}.webp',
        );
        if (_disposed) {
          return;
        }
        if (!await picture.decode(Uint8List.sublistView(data))) {
          AppLogger.error('Unreadable picture ${picture.name}', tag: _tag);
        }
      } on Object catch (e) {
        AppLogger.error('No picture ${picture.name}', tag: _tag, error: e);
      }
    }
    _loaded.add(place);
  }

  Future<void> _free(StagePlace place) async {
    for (final ImageAsset picture in _places[place]!) {
      if (_disposed) {
        return;
      }
      await picture.decode(_nothing);
    }
  }
}
