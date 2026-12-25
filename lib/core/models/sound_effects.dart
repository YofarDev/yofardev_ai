import 'package:freezed_annotation/freezed_annotation.dart';

import '../utils/logger.dart';

part 'sound_effects.freezed.dart';
part 'sound_effects.g.dart';

// Backward compatibility: keep old enum during migration
enum SoundEffects {
  spookyTheme,
  drumsRoll,
  crowdLaughing,
  audienceClapping,
  glassBreak,
  sadTrombone,
  magicWand,
  frenchTheme,
  batmanTheme,
  oldPhoneRingtone,
  policeSiren,
  hallelujah,
  doorKnocking,
  asianTheme,
  robotWalking,
  uwu,
  christmasBells,
  whoosh;

  /// The files are named after the values.
  String getPath() => 'assets/$asset';

  /// The file relative to `assets/`, as the audio players take it.
  String get asset => 'sound_effects/$name.wav';

  /// How loud a touch on the stage plays it: the whoosh is recorded at full
  /// scale, the others far below.
  double get volume => this == whoosh ? 0.3 : 0.6;

  /// Convert string to SoundEffects enum
  static SoundEffects? fromString(String value) {
    try {
      return SoundEffects.values.firstWhere(
        (SoundEffects e) => e.name == value,
      );
    } catch (e) {
      AppLogger.debug(
        'Unknown sound effect value: $value ($e)',
        tag: 'SoundEffects',
      );
      return null;
    }
  }
}

/// Reads a stored or LLM-written name.
extension SoundEffectsStringExtension on String {
  SoundEffects? getSoundEffectFromString() => SoundEffects.fromString(this);
}

@freezed
sealed class SoundEffect with _$SoundEffect {
  const factory SoundEffect({
    required String name,
    required String path,
    @Default(1.0) double volume,
  }) = _SoundEffect;

  factory SoundEffect.fromJson(Map<String, dynamic> json) =>
      _$SoundEffectFromJson(json);
}
