import 'package:flutter_test/flutter_test.dart';

import '../../support/seeded_fixture.dart';

void main() {
  test('screenshot fixture ordering remains reproducible', () {
    final SeededFixture fixture = SeededFixture(1);
    expect(List<int>.generate(5, (int _) => fixture.next()), <int>[
      16807,
      282475249,
      1622650073,
      984943658,
      1144108930,
    ]);
    expect(SeededFixture(1).pick(<String>['short', 'long']), 'long');
    expect(() => SeededFixture(0), throwsRangeError);
  });
}
