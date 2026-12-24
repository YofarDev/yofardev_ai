/// The names of `assets/rive/stage.riv` the view uses by itself; the other
/// numbers, the colours and the triggers are named by the `StageLife` frame.
abstract final class GhibliStageContract {
  static const String assetPath = 'assets/rive/stage.riv';
  static const String artboard = 'Main';
  static const String stateMachine = 'Main';
  static const String viewModel = 'Ghibli';

  /// The place moves sideways by this (artboard px) on narrow screens.
  static const String cadre = 'cadre';
  static const String wave = 'wave';

  /// The mouth's node, at the head's pivot: the lips are `RiveStageView.mouthOffset` away
  /// in its own space.
  static const String mouthNode = 'mouth_t';
}
