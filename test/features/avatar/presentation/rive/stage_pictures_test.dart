import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rive/rive.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/presentation/rive/stage_pictures.dart';

const StagePlace _library = StagePlace.library;
const StagePlace _beach = StagePlace.beach;

void main() {
  late _Folder folder;
  late StagePictures pictures;
  late Map<String, _Picture> drawn;

  setUp(() {
    folder = _Folder();
    pictures = StagePictures(bundle: folder);
    drawn = <String, _Picture>{
      for (final String name in <String>[
        'library-room',
        'library-sky',
        'beach-sea',
      ])
        name: _Picture(name),
    };
    for (final _Picture picture in drawn.values) {
      expect(pictures.keep(picture, null), isTrue);
    }
  });
  tearDown(() => pictures.dispose());

  test('leaves to the file what is inside it, and what no place owns', () {
    expect(pictures.keep(_Picture('cafe-room'), Uint8List(4)), isFalse);
    expect(pictures.keep(_Picture('nowhere-room'), null), isFalse);
    expect(pictures.keep(_Picture('cafe-room'), Uint8List(0)), isTrue);
  });

  test('a place is ready once all its pictures are there', () async {
    expect(pictures.ready(StagePlace.campfire), isTrue);
    expect(pictures.ready(_library), isFalse);
    folder.gate = Completer<void>();
    final Future<void> loading = pictures.want(<StagePlace>{_library});
    await pumpEventQueue();
    expect(pictures.ready(_library), isFalse);
    folder.gate!.complete();
    await loading;
    expect(pictures.ready(_library), isTrue);
    expect(folder.asked, <String>[
      'assets/rive/stage/library-room.webp',
      'assets/rive/stage/library-sky.webp',
    ]);
    expect(pictures.ready(_beach), isFalse);
  });

  test(
    'two places at once during a cross-fade, then the first is freed',
    () async {
      await pictures.want(<StagePlace>{_library});
      await pictures.want(<StagePlace>{_library, _beach});
      expect(pictures.ready(_library), isTrue);
      expect(pictures.ready(_beach), isTrue);
      await pictures.want(<StagePlace>{_beach});
      expect(pictures.ready(_library), isFalse);
      expect(drawn['library-room']!.whole, isFalse);
      expect(drawn['library-sky']!.whole, isFalse);
      expect(drawn['beach-sea']!.whole, isTrue);
      await pictures.want(<StagePlace>{_library});
      expect(drawn['library-room']!.whole, isTrue);
    },
  );

  test('a change of mind while loading ends with the last wish', () async {
    folder.gate = Completer<void>();
    final Future<void> first = pictures.want(<StagePlace>{_library});
    await pumpEventQueue();
    final Future<void> second = pictures.want(<StagePlace>{_beach});
    folder.gate!.complete();
    await Future.wait(<Future<void>>[first, second]);
    expect(pictures.ready(_beach), isTrue);
    expect(pictures.ready(_library), isFalse);
    expect(drawn['library-room']!.whole, isFalse);
    expect(folder.asked, isNot(contains(endsWith('library-sky.webp'))));
  });

  test('a missing picture does not keep the place closed', () async {
    folder.missing = 'library-room';
    await pictures.want(<StagePlace>{_library});
    expect(pictures.ready(_library), isTrue);
    expect(drawn['library-sky']!.whole, isTrue);
  });

  test('disposed while loading, no picture is touched any more', () async {
    folder.gate = Completer<void>();
    final Future<void> loading = pictures.want(<StagePlace>{_library});
    await pumpEventQueue();
    pictures.dispose();
    folder.gate!.complete();
    await loading;
    expect(drawn.values.every((_Picture p) => p.disposed), isTrue);
    expect(drawn.values.any((_Picture p) => p.whole), isFalse);
  });
}

/// The pictures' folder: 1,000 bytes each, handed out once [gate] opens.
class _Folder extends Fake implements AssetBundle {
  final List<String> asked = <String>[];
  Completer<void>? gate;
  String? missing;

  @override
  Future<ByteData> load(String key) async {
    asked.add(key);
    await gate?.future;
    if (missing != null && key.contains(missing!)) {
      throw StateError('no $key');
    }
    return ByteData(1000);
  }
}

class _Picture extends Fake implements ImageAsset {
  _Picture(this.name);

  @override
  final String name;

  /// Whether it holds its drawing, not the pixel that frees it.
  bool whole = false;
  bool disposed = false;

  @override
  Future<bool> decode(Uint8List bytes) async {
    expect(disposed, isFalse);
    whole = bytes.length == 1000;
    return true;
  }

  @override
  void dispose() => disposed = true;
}
