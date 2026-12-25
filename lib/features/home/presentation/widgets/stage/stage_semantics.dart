import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/design/rive/ui_kit.dart';
import '../../../../../core/l10n/generated/app_localizations.dart';
import '../../../../../core/models/avatar_scene.dart';
import '../../../../avatar/avatar.dart';
import './scene_picker_sheet.dart';

/// The stage as one screen-reader node.
///
/// Label: "<assistant> in the <scene> scene" (the app's name: the persona
/// has no name of its own); value: the phase ("listening", "thinking",
/// "speaking" or "idle", from the composer's mode). Not a live region: the
/// caption already is one.
///
/// Its custom actions are what can be touched on the drawn stage, such as the
/// fire and the owl at the campfire ([onProp] runs what a tap on it runs). The Rive view in [child] is excluded from semantics, so no stray node
/// comes from it.
///
/// Needs an [AvatarCubit] above it (the scene on screen).
class StageSemantics extends StatelessWidget {
  const StageSemantics({
    super.key,
    required this.composerMode,
    required this.onProp,
    required this.child,
  });

  /// The composer's mode, for the phase.
  final ValueListenable<ComposerOrbState> composerMode;

  /// A prop's action: the `propId` tapped.
  final ValueChanged<String> onProp;

  /// The Rive stage (place and character).
  final Widget child;

  /// The localized phase [mode] reads as.
  static String phaseLabel(AppLocalizations l10n, ComposerOrbState mode) =>
      switch (mode) {
        ComposerOrbState.listening => l10n.stagePhaseListening,
        ComposerOrbState.thinking => l10n.stagePhaseThinking,
        ComposerOrbState.speaking => l10n.stagePhaseSpeaking,
        ComposerOrbState.idle ||
        ComposerOrbState.typing ||
        ComposerOrbState.error => l10n.stagePhaseIdle,
      };

  /// The node's label for [scene].
  static String label(AppLocalizations l10n, AvatarScene scene) =>
      l10n.stageSemanticsLabel(l10n.appName, sceneName(l10n, scene));

  /// The action labels of [scene], in the order the node lists them.
  static List<String> actionLabels(
    AppLocalizations l10n,
    AvatarScene scene,
  ) => <String>[
    for (final String propId in _props(scene)) ?stagePropAction(l10n, propId),
  ];

  /// A scene without a drawing shows the campfire.
  static List<String> _props(AvatarScene scene) => switch (scene.onStage) {
    AvatarScene.campfire => const <String>['fire', 'owl'],
    AvatarScene.livingRoom => const <String>['lamp', 'cat'],
    AvatarScene.trainCompartment => const <String>['curtain'],
    AvatarScene.library => const <String>['lamp', 'clock', 'storm'],
    AvatarScene.cafe => const <String>['espresso', 'window'],
    AvatarScene.beach => const <String>['seagull', 'wave'],
    AvatarScene.forestCabin => const <String>['squirrel', 'branch'],
    AvatarScene.deepSpace => const <String>['lamp', 'planet'],
    AvatarScene.workshop => const <String>['plane', 'sky'],
    AvatarScene.greenhouse => const <String>['lamp', 'plant', 'water'],
    AvatarScene.rooftop || AvatarScene.mountainHut => const <String>[],
  };

  @override
  Widget build(BuildContext context) {
    final Widget stage = ExcludeSemantics(child: child);
    return BlocSelector<AvatarCubit, AvatarState, AvatarScene>(
      selector: (AvatarState state) => state.scene,
      builder: (BuildContext context, AvatarScene scene) {
        return ValueListenableBuilder<ComposerOrbState>(
          valueListenable: composerMode,
          child: stage,
          builder:
              (BuildContext context, ComposerOrbState mode, Widget? child) {
                final AppLocalizations l10n = AppLocalizations.of(context);
                return Semantics(
                  container: true,
                  liveRegion: false,
                  label: label(l10n, scene),
                  value: phaseLabel(l10n, mode),
                  customSemanticsActions: _actions(l10n, scene),
                  child: child,
                );
              },
        );
      },
    );
  }

  Map<CustomSemanticsAction, VoidCallback> _actions(
    AppLocalizations l10n,
    AvatarScene scene,
  ) {
    final Map<CustomSemanticsAction, VoidCallback> actions =
        <CustomSemanticsAction, VoidCallback>{};
    for (final String propId in _props(scene)) {
      final String? label = stagePropAction(l10n, propId);
      if (label != null) {
        actions[CustomSemanticsAction(label: label)] = () => onProp(propId);
      }
    }
    return actions;
  }
}

/// The localized action for the `propId` [propId] (null: unknown).
String? stagePropAction(AppLocalizations l10n, String propId) =>
    switch (propId) {
      'fire' => l10n.stagePropFire,
      'owl' => l10n.stagePropOwl,
      'lamp' => l10n.stagePropLamp,
      'cat' => l10n.stagePropCat,
      'curtain' => l10n.stagePropCurtain,
      'wave' => l10n.stagePropWave,
      'branch' => l10n.stagePropBranch,
      'plane' => l10n.stagePropPlane,
      'water' => l10n.stagePropWater,
      // the props of the scenes that have no drawing yet
      'tv' => l10n.stagePropTv,
      'plant' => l10n.stagePropPlant,
      'tent' => l10n.stagePropTent,
      'sky' => l10n.stagePropSky,
      'crab' => l10n.stagePropCrab,
      'umbrella' => l10n.stagePropUmbrella,
      'seagull' => l10n.stagePropSeagull,
      'planet' => l10n.stagePropPlanet,
      'storm' => l10n.stagePropStorm,
      'ufo' => l10n.stagePropUfo,
      'rubberDuck' => l10n.stagePropRubberDuck,
      'cup' => l10n.stagePropCup,
      'espresso' => l10n.stagePropEspresso,
      'window' => l10n.stagePropWindow,
      'fish' => l10n.stagePropFish,
      'telescope' => l10n.stagePropTelescope,
      'antenna' => l10n.stagePropAntenna,
      'pigeon' => l10n.stagePropPigeon,
      'moon' => l10n.stagePropMoon,
      'stove' => l10n.stagePropStove,
      'dog' => l10n.stagePropDog,
      'bell' => l10n.stagePropBell,
      'lantern' => l10n.stagePropLantern,
      'pinwheel' => l10n.stagePropPinwheel,
      'squirrel' => l10n.stagePropSquirrel,
      'woodpile' => l10n.stagePropWoodpile,
      'suitcase' => l10n.stagePropSuitcase,
      'ladybug' => l10n.stagePropLadybug,
      'book' => l10n.stagePropBook,
      'globe' => l10n.stagePropGlobe,
      'clock' => l10n.stagePropClock,
      'mouse' => l10n.stagePropMouse,
      _ => null,
    };
