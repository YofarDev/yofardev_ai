import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/glide.dart';

void main() {
  test('from rest: half way at half time, there at the end, then it stays', () {
    const Glide g = Glide(from: 1, to: 3, seconds: 2);
    expect(g.at(-1), 1);
    expect(g.at(0), 1);
    expect(g.at(1), closeTo(2, 1e-12));
    expect(g.at(2), 3);
    expect(g.at(9), 3);
    expect(g.speedAt(0), 0);
    expect(g.speedAt(2), 0);
  });

  test('leaves at the speed it was given and arrives with none', () {
    const Glide g = Glide(from: 5, to: 0, seconds: 2, speed: 3);
    expect((g.at(1e-6) - g.at(0)) / 1e-6, closeTo(3, 1e-4));
    expect(g.speedAt(0), 3);
    expect(g.at(1.9999), closeTo(0, 1e-6));
    expect(g.speedAt(1.9999), closeTo(0, 1e-5));
  });

  test('speedAt is the slope of at', () {
    const Glide g = Glide(from: 5, to: 0, seconds: 2, speed: -4);
    for (double t = 0.1; t < 2; t += 0.1) {
      final double slope = (g.at(t + 1e-6) - g.at(t - 1e-6)) / 2e-6;
      expect(g.speedAt(t), closeTo(slope, 1e-5));
    }
  });

  test('no length: already there', () {
    const Glide g = Glide(from: 5, to: 2, seconds: 0, speed: 3);
    expect(g.at(0), 2);
    expect(g.speedAt(0), 0);
  });
}
