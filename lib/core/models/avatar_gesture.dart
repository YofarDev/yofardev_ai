/// Gestures the avatar plays. Names mirror `rive/CONTRACT.md`
/// (`AvatarVM.gestureId`); v11 appends `thumbsUp`, `count` and `grab` (the
/// journey's jacket reach), v13 `signature` (the worn costume's signature
/// move, played by the app when a costume is put on).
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
