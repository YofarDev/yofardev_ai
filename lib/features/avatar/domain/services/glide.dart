/// One number gliding from a value and a speed to rest at another value, in
/// a given time: the minimum-jerk curve (a quintic). It leaves at the speed
/// it was given and arrives with no speed and no acceleration, so a move that
/// takes over from another one shows no jolt.
class Glide {
  const Glide({
    required this.from,
    required this.to,
    required this.seconds,
    this.speed = 0,
  });

  final double from;
  final double to;

  /// Speed at the start, units per second.
  final double speed;

  /// Length of the glide; zero or less is already there.
  final double seconds;

  /// The value [t] seconds after the start.
  double at(double t) {
    if (seconds <= 0 || t >= seconds) {
      return to;
    }
    final double s = t <= 0 ? 0 : t / seconds;
    final double s3 = s * s * s;
    final double done = s3 * (10 - 15 * s + 6 * s * s);
    final double carried = s - s3 * (6 - 8 * s + 3 * s * s);
    return from + (to - from) * done + speed * seconds * carried;
  }

  /// The speed [t] seconds after the start, units per second.
  double speedAt(double t) {
    if (seconds <= 0 || t >= seconds) {
      return 0;
    }
    final double s = t <= 0 ? 0 : t / seconds;
    final double s2 = s * s;
    final double done = 30 * s2 * (1 - s) * (1 - s);
    final double carried = 1 - s2 * (18 - 32 * s + 15 * s2);
    return (to - from) * done / seconds + speed * carried;
  }
}
