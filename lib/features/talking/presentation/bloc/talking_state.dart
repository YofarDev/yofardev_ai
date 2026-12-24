import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/models/talking_phase.dart';

part 'talking_state.freezed.dart';

/// Mouth animation states for lip-sync
enum MouthState { closed, slightly, semi, open, wide }

@freezed
sealed class TalkingState with _$TalkingState {
  const factory TalkingState.idle([
    @Default(MouthState.closed) MouthState mouthState,
  ]) = IdleState;

  /// A reply is on its way: the avatar thinks.
  const factory TalkingState.generating([
    @Default(MouthState.closed) MouthState mouthState,
  ]) = GeneratingState;

  /// The reply is being spoken.
  const factory TalkingState.speaking([
    @Default(MouthState.closed) MouthState mouthState,
  ]) = SpeakingState;
}

extension TalkingPhaseX on TalkingState {
  TalkingPhase get phase => map(
    idle: (_) => TalkingPhase.idle,
    generating: (_) => TalkingPhase.generating,
    speaking: (_) => TalkingPhase.speaking,
  );

  /// Whether a reply is under way, thought about or spoken.
  bool get shouldShowTalking => phase != TalkingPhase.idle;
}
