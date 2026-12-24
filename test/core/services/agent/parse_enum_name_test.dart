import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/services/agent/avatar_tool.dart';

void main() {
  test('finds a value whatever the case and the separators', () {
    for (final String name in <String>[
      'pinkHoodie',
      'pink hoodie',
      'pink_hoodie',
      'Pink-Hoodie',
      'PINKHOODIE',
    ]) {
      expect(
        parseEnumName(AvatarTop.values, name),
        AvatarTop.pinkHoodie,
        reason: name,
      );
    }
    expect(parseEnumName(AvatarTop.values, 'cape'), isNull);
  });
}
