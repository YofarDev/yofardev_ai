/// Device performance tier chosen by the quality probe. Gates the
/// expensive avatar features.
///
/// Ordered from the cheapest to the richest: [index] compares tiers
/// ([lowest]). The getters below say what art each tier shows, and
/// [frameBudgetMs] the time it has to draw a frame.
enum QualityTier {
  low,
  high,
  ultra;

  /// Per-scene particle budget.
  int get particleBudget => switch (this) {
    QualityTier.low => 0,
    QualityTier.high => 40,
    QualityTier.ultra => 120,
  };

  /// The frame budget of the tier's target refresh rate:
  /// low 60 Hz, high 90 Hz, ultra 120 Hz.
  double get frameBudgetMs => switch (this) {
    QualityTier.low => 16.7,
    QualityTier.high => 11.1,
    QualityTier.ultra => 8.3,
  };

  /// The tier one step down (low stays low).
  QualityTier get oneBelow =>
      this == QualityTier.low ? QualityTier.low : QualityTier.values[index - 1];

  /// The cheapest of [tiers] ([QualityTier.ultra] when empty).
  static QualityTier lowest(Iterable<QualityTier> tiers) {
    QualityTier result = QualityTier.ultra;
    for (final QualityTier tier in tiers) {
      if (tier.index < result.index) {
        result = tier;
      }
    }
    return result;
  }

  /// Whether the camera pushes in slowly during a sentence (low: cuts only).
  bool get allowsCameraCreep => this != QualityTier.low;

  /// Whether the speech bubble is placed once per sentence, like reduce
  /// motion, instead of following the mouth (low).
  bool get placesCaptionOnce => this == QualityTier.low;

  /// Every how many advances the avatar's `MouthAnchor` is read: ultra every
  /// frame, high every 2nd; null on low (once per sentence).
  int? get mouthAnchorStride => switch (this) {
    QualityTier.low => null,
    QualityTier.high => 2,
    QualityTier.ultra => 1,
  };
}
