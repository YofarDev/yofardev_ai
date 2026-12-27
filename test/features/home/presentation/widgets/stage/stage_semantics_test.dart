import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:yofardev_ai/core/design/rive/ui_kit.dart';
import 'package:yofardev_ai/core/design/theme/app_theme.dart';
import 'package:yofardev_ai/core/l10n/app_localization_delegates.dart';
import 'package:yofardev_ai/core/l10n/generated/app_localizations.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart';
import 'package:yofardev_ai/features/home/presentation/widgets/stage/stage_semantics.dart';

import '../../../stage_harness.dart';

/// The custom actions' labels on [node], in order.
List<String> actionLabels(SemanticsNode node) => <String>[
  for (final int id
      in node.getSemanticsData().customSemanticsActionIds ?? const <int>[])
    CustomSemanticsAction.getAction(id)!.label!,
];

/// Runs [node]'s custom action [label].
void perform(WidgetTester tester, SemanticsNode node, String label) {
  final int id = node.getSemanticsData().customSemanticsActionIds!.firstWhere(
    (int id) => CustomSemanticsAction.getAction(id)!.label == label,
  );
  node.owner!.performAction(node.id, SemanticsAction.customAction, id);
}

/// The stage is one node; what can be touched at the campfire (the fire, the
/// owl) is its custom actions.
void main() {
  late MockAvatarCubit avatar;
  late Driven<AvatarState> state;
  late ValueNotifier<ComposerOrbState> mode;
  late List<String> props;

  setUp(() {
    avatar = MockAvatarCubit();
    state = Driven<AvatarState>(
      const AvatarState(
        avatar: Avatar(),
        avatarConfig: AvatarConfig(),
        scene: AvatarScene.campfire,
      ),
    );
    when(() => avatar.state).thenAnswer((_) => state.state);
    when(() => avatar.stream).thenAnswer((_) => state.controller.stream);
    mode = ValueNotifier<ComposerOrbState>(ComposerOrbState.idle);
    props = <String>[];
  });

  tearDown(() => mode.dispose());

  Future<void> pump(WidgetTester tester, {Locale locale = const Locale('en')}) {
    return tester.pumpWidget(
      BlocProvider<AvatarCubit>.value(
        value: avatar,
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StageSemantics(
            composerMode: mode,
            onProp: props.add,
            // a stand-in for the Rive layers: its semantics must not leak
            child: Semantics(
              label: 'stray rive node',
              button: true,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  SemanticsNode stage(WidgetTester tester, String label) =>
      tester.getSemantics(find.bySemanticsLabel(label));

  testWidgets('label, value and the campfire actions (en)', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester);
    final SemanticsNode node = stage(
      tester,
      'Yofardev AI in the Campfire scene',
    );
    expect(node.getSemanticsData().value, 'idle');
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isFalse);
    expect(actionLabels(node), <String>['Tap the fire', 'Poke the owl']);
    // the Rive layer is excluded
    expect(find.bySemanticsLabel('stray rive node'), findsNothing);
    expect(node.mergeAllDescendantsIntoThisNode, isFalse);
    expect(node.childrenCount, 0);
    handle.dispose();
  });

  testWidgets('a campfire action runs the tap', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester);
    final SemanticsNode node = stage(
      tester,
      'Yofardev AI in the Campfire scene',
    );
    perform(tester, node, 'Poke the owl');
    perform(tester, node, 'Tap the fire');
    expect(props, <String>['owl', 'fire']);
    handle.dispose();
  });

  testWidgets('the phase follows the composer', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester);
    const String label = 'Yofardev AI in the Campfire scene';
    for (final (ComposerOrbState m, String value)
        in <(ComposerOrbState, String)>[
          (ComposerOrbState.listening, 'listening'),
          (ComposerOrbState.thinking, 'thinking'),
          (ComposerOrbState.speaking, 'speaking'),
          (ComposerOrbState.typing, 'idle'),
          (ComposerOrbState.error, 'idle'),
          (ComposerOrbState.idle, 'idle'),
        ]) {
      mode.value = m;
      await tester.pump();
      expect(stage(tester, label).getSemanticsData().value, value);
    }
    handle.dispose();
  });

  testWidgets('a scene change swaps the label and the actions (fr)', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await pump(tester, locale: const Locale('fr'));
    state.emit(state.state.copyWith(scene: AvatarScene.mountainHut));
    await tester.pump();
    final SemanticsNode node = stage(
      tester,
      'Yofardev AI dans le décor Refuge',
    );
    expect(node.getSemanticsData().value, 'au repos');
    expect(actionLabels(node), <String>[
      'Toucher le feu',
      'Pousser la bouilloire',
      'Appeler une bourrasque',
    ]);
    handle.dispose();
  });

  testWidgets('every scene offers its props, in both languages', (
    WidgetTester tester,
  ) async {
    for (final Locale locale in const <Locale>[Locale('en'), Locale('fr')]) {
      final AppLocalizations l10n = await AppLocalizations.delegate.load(
        locale,
      );
      for (final AvatarScene scene in AvatarScene.values) {
        expect(
          StageSemantics.actionLabels(l10n, scene),
          hasLength(switch (scene) {
            AvatarScene.mountainHut ||
            AvatarScene.library ||
            AvatarScene.deepSpace ||
            AvatarScene.greenhouse => 3,
            AvatarScene.campfire ||
            AvatarScene.livingRoom ||
            AvatarScene.cafe ||
            AvatarScene.beach ||
            AvatarScene.forestCabin => 2,
            AvatarScene.trainCompartment => 1,
          }),
          reason: '${scene.name} (${locale.languageCode})',
        );
      }
    }
  });
}
