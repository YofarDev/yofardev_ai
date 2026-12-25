import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/sound_effects.dart';

void main() {
  test('every sound effect names a file that exists', () {
    for (final SoundEffects effect in SoundEffects.values) {
      expect(File(effect.getPath()).existsSync(), isTrue, reason: effect.name);
    }
  });
}
