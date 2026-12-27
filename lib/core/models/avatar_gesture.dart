/// Gestures the avatar plays. The stage draws [llmCues] (the wave, and the
/// moves of the head); any other ends at once. The names are stored in chats.
enum AvatarGesture {
  wave,
  laugh,
  facepalm,
  shrug,
  nod,
  headshake,
  clap,
  think,
  thumbsUp,
  count,
  grab,
  signature;

  /// The inline gesture cues the LLM is offered and may fire mid-reply: the
  /// ones the stage draws. The other values stay for stored data; their cues
  /// are dropped from replies.
  static const List<AvatarGesture> llmCues = <AvatarGesture>[
    AvatarGesture.wave,
    AvatarGesture.nod,
    AvatarGesture.headshake,
    AvatarGesture.think,
    AvatarGesture.laugh,
  ];
}
