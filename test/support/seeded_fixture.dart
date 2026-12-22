/// Stable fixture sequence for tests and screenshots. Create one per scenario
/// and keep input lists in a defined order. Never use for secrets.
class SeededFixture {
  SeededFixture(int seed)
    : _state = RangeError.checkValueInInterval(seed, 1, _modulus - 1, 'seed');

  static const int _modulus = 2147483647;
  int _state;

  /// Park-Miller with a product below 2^53 on web and native targets.
  int next() => _state = (_state * 16807) % _modulus;

  T pick<T>(List<T> values) {
    if (values.isEmpty) throw ArgumentError.value(values, 'values');
    return values[next() % values.length];
  }
}
