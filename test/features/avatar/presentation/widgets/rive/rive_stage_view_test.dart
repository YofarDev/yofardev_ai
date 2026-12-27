// ftest:isolate (loads the real .riv: the native library starts once per isolate)
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/presentation/bloc/avatar_state.dart';
import 'package:yofardev_ai/features/avatar/presentation/widgets/rive/rive_stage_view.dart';

import '../../../../../support/stage_harness.dart';

void main() {
  late StageHarness stage;
  setUp(() => stage = StageHarness());
  tearDown(() => stage.dispose());

  testWidgets('loads, shows its place once and has every name it writes', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    final RiveStageViewState view = stage.key.currentState!;
    expect(stage.heard.shown, <AvatarScene>[AvatarScene.campfire]);
    await tester.tapAt(stage.onScreen(const Offset(660, 700), phone));
    await stage.frames(tester, 30);
    await tester.tapAt(stage.onScreen(const Offset(660, 700), phone));
    await stage.frames(tester, 30);
    expect(view.missing, isEmpty);
    expect(view.numberValue('cadre'), closeTo(-79.0, 0.5));
    expect(view.numberValue('bgRefuge'), 0);
  });

  testWidgets('reports the lips, not the head pivot', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester, still: true);
    expect(stage.mouth.anchor.value!.dx, closeTo(423, 4));
    expect(stage.mouth.anchor.value!.dy, closeTo(752, 6));
  });

  testWidgets('a new place reaches the file and is announced once', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    await tester.pumpWidget(
      stage.app(stageState(scene: AvatarScene.mountainHut)),
    );
    await stage.frames(tester, 60);
    final RiveStageViewState view = stage.key.currentState!;
    expect(view.numberValue('bgRefuge'), closeTo(1, 0.01));
    // slid, to show the hearth
    expect(view.numberValue('cadre'), closeTo(-138, 1));
    expect(stage.heard.shown, <AvatarScene>[
      AvatarScene.campfire,
      AvatarScene.mountainHut,
    ]);
    // the campfire is not there any more: the wall beside the hearth
    await tester.tapAt(
      stage.onScreen(const Offset(680, 700), phone, StagePlace.mountainHut),
    );
    await stage.frames(tester, 3);
    expect(stage.heard.props, isEmpty);
  });

  const HeadTarget glance = HeadTarget(.6, .2, idle: true);
  const HeadTarget lookup = HeadTarget(.6, -.5, reading: true);
  for (final (AvatarScene scene, String what, HeadTarget target, bool turns)
      in <(AvatarScene, String, HeadTarget, bool)>[
        (AvatarScene.library, 'an idle glance', glance, false),
        (AvatarScene.library, 'a lookup', lookup, true),
        (AvatarScene.campfire, 'an idle glance', glance, true),
      ]) {
    testWidgets('${scene.name}: $what '
        '${turns ? 'turns' : 'does not turn'} the head', (
      WidgetTester tester,
    ) async {
      final AvatarState rest = stageState(scene: scene);
      await stage.mount(tester, state: rest);
      await tester.pumpWidget(stage.app(rest.copyWith(headTarget: target)));
      await stage.frames(tester, 36);
      expect(
        stage.key.currentState!.numberValue('lookX'),
        turns ? greaterThan(.3) : lessThan(.15),
      );
      await stage.drain(tester);
    });
  }

  testWidgets('every costume reaches the file, which has every name written', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester, state: stageState(costume: AvatarCostume.batman));
    final RiveStageViewState view = stage.key.currentState!;
    expect(view.numberValue('tenue_corps'), 1, reason: 'dressed at load');
    expect(stage.heard.sounds, isNot(contains('cloth')));

    for (final (AvatarCostume costume, double body, double space)
        in <(AvatarCostume, double, double)>[
          (AvatarCostume.robocop, 2, 0),
          (AvatarCostume.singularity, 0, 1),
          (AvatarCostume.batman, 1, 0),
          (AvatarCostume.none, 0, 0),
        ]) {
      stage.heard.sounds.clear();
      await tester.pumpWidget(stage.app(stageState(costume: costume)));
      await stage.frames(tester, 60);
      expect(view.numberValue('tenue_corps'), body, reason: costume.name);
      expect(view.numberValue('tenue_espace'), space, reason: costume.name);
      expect(
        stage.heard.sounds.where((String s) => s == 'cloth'),
        hasLength(1),
        reason: costume.name,
      );
    }
    expect(view.missing, isEmpty);
  });

  testWidgets('a wave raises the arm, then ends once', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    await tester.pumpWidget(
      stage.app(stageState(gesture: AvatarGesture.wave, seq: 1)),
    );
    await stage.frames(tester, 5);
    expect(stage.key.currentState!.waveValue, isTrue);
    await stage.frames(tester, 90);
    expect(stage.key.currentState!.waveValue, isFalse);
    expect(stage.heard.gestures, 1);
  });

  testWidgets('the gesture already in the state at load is not played', (
    WidgetTester tester,
  ) async {
    await stage.mount(
      tester,
      state: stageState(gesture: AvatarGesture.wave, seq: 4),
    );
    await stage.frames(tester, 90);
    expect(stage.heard.gestures, 0);
  });

  for (final Size size in const <Size>[
    phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets('a tap on the fire, the owl and the head at $size', (
      WidgetTester tester,
    ) async {
      await stage.mount(tester, size: size);
      await tester.tapAt(stage.onScreen(const Offset(660, 700), size));
      await tester.pump();
      expect(stage.heard.props, <String>['fire']);
      // the owl is above the screen in landscape
      if (size.height > size.width) {
        await tester.tapAt(stage.onScreen(const Offset(640, 340), size));
        await tester.pump();
        expect(stage.heard.props, <String>['fire', 'owl']);
      }
      final double k = size.width / 832 > size.height / 1248
          ? size.width / 832
          : size.height / 1248;
      await tester.tapAt(
        size.center(Offset.zero) + const Offset(0, 650 - 624) * k,
      );
      await tester.pump();
      expect(stage.heard.zones, <String>['head']);
      expect(stage.heard.below, 0);
    });
  }

  for (final Size size in const <Size>[
    phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets('a tap on the lamp and the cat at $size', (
      WidgetTester tester,
    ) async {
      await stage.mount(
        tester,
        state: stageState(scene: AvatarScene.livingRoom),
        size: size,
      );
      final RiveStageViewState view = stage.key.currentState!;
      final double k = size.width / 832 > size.height / 1248
          ? size.width / 832
          : size.height / 1248;
      Future<void> tap(Offset art) async {
        final Offset at =
            size.center(Offset.zero) + (art - const Offset(416, 624)) * k;
        // both must be on screen, whatever its shape
        expect((Offset.zero & size).contains(at), isTrue);
        await tester.tapAt(at);
        await stage.frames(tester, 20);
      }

      expect(view.numberValue('cadre'), closeTo(0, 0.01));
      expect(view.numberValue('salonLampe'), 1);
      await tap(const Offset(150, 620));
      expect(stage.heard.props, <String>['lamp']);
      expect(view.numberValue('salonLampe'), closeTo(0, .01));
      await tap(const Offset(655, 725));
      expect(stage.heard.props, <String>['lamp', 'cat']);
      expect(view.numberValue('salonChatTete'), greaterThan(.9));
      expect(stage.heard.sounds, <String>['lamp', 'purr']);
      expect(stage.heard.zones, isEmpty);
      expect(stage.heard.below, 0);
      expect(view.missing, isEmpty);
    });
  }

  for (final Size size in const <Size>[
    phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets('the curtains at $size', (WidgetTester tester) async {
      await stage.mount(
        tester,
        state: stageState(scene: AvatarScene.trainCompartment),
        size: size,
      );
      final RiveStageViewState view = stage.key.currentState!;
      final double k = size.width / 832 > size.height / 1248
          ? size.width / 832
          : size.height / 1248;
      Future<void> tap(Offset art) async {
        final Offset at =
            size.center(Offset.zero) + (art - const Offset(416, 624)) * k;
        expect((Offset.zero & size).contains(at), isTrue);
        await tester.tapAt(at);
        await stage.frames(tester, 20);
      }

      expect(view.numberValue('cadre'), closeTo(0, 0.01));
      expect(view.numberValue('bgTrain'), 1);
      expect(view.numberValue('trainRideau'), 0);
      // the landscape is not a prop
      await tap(const Offset(400, 480));
      expect(stage.heard.props, isEmpty);
      await tap(const Offset(660, 500));
      expect(stage.heard.props, <String>['curtain']);
      expect(view.numberValue('trainRideau'), 4);
      // drawn, they are touched all across the window, not through the head
      await tap(const Offset(416, 650));
      expect(stage.heard.zones, <String>['head']);
      expect(view.numberValue('trainRideau'), 4);
      await tap(const Offset(400, 480));
      expect(stage.heard.props, <String>['curtain', 'curtain']);
      expect(view.numberValue('trainRideau'), 0);
      await tap(const Offset(170, 500));
      expect(view.numberValue('trainRideau'), 4);
      expect(stage.heard.sounds, <String>['curtain', 'curtain', 'curtain']);
      expect(view.missing, isEmpty);
    });
  }

  testWidgets('the tunnel is reported once at each end, also when the place '
      'changes inside', (WidgetTester tester) async {
    await stage.mount(
      tester,
      state: stageState(scene: AvatarScene.trainCompartment),
    );
    final RiveStageViewState view = stage.key.currentState!..startTunnel();
    await stage.frames(tester, 330);
    expect(stage.heard.tunnels, <bool>[true, false]);
    expect(view.numberValue('trainNoir'), lessThan(.2));
    view.startTunnel();
    await stage.frames(tester, 100);
    expect(stage.heard.tunnels, <bool>[true, false, true]);
    expect(view.numberValue('trainNoir'), greaterThan(.9));
    await tester.pumpWidget(stage.app(stageState()));
    await stage.frames(tester, 3);
    expect(stage.heard.tunnels, <bool>[true, false, true, false]);
    expect(view.missing, isEmpty);
  });

  testWidgets('reduced motion: the tunnel never comes', (
    WidgetTester tester,
  ) async {
    await stage.mount(
      tester,
      state: stageState(scene: AvatarScene.trainCompartment),
      still: true,
    );
    stage.key.currentState!.startTunnel();
    await stage.frames(tester, 100);
    expect(stage.heard.tunnels, isEmpty);
    expect(stage.key.currentState!.numberValue('trainTunnel'), 0);
  });

  testWidgets('touchProp moves the prop without reporting a tap', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester, state: stageState(scene: AvatarScene.livingRoom));
    final RiveStageViewState view = stage.key.currentState!..touchProp('lamp');
    await stage.frames(tester, 20);
    expect(view.numberValue('salonLampe'), closeTo(0, .01));
    expect(stage.heard.sounds, <String>['lamp']);
    expect(stage.heard.props, isEmpty);
    // not in this place
    view.touchProp('owl');
    await stage.frames(tester, 20);
    expect(stage.heard.sounds, <String>['lamp']);
  });

  testWidgets('a tap elsewhere goes through', (WidgetTester tester) async {
    await stage.mount(tester);
    await tester.tapAt(const Offset(30, 200));
    await tester.pump();
    expect(stage.heard.below, 1);
    expect(stage.heard.props, isEmpty);
    expect(stage.heard.zones, isEmpty);
  });

  testWidgets('a rub in the fire is announced once', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    await tester.dragFrom(
      stage.onScreen(const Offset(660, 650), phone),
      const Offset(0, 120),
    );
    await tester.pump();
    expect(stage.heard.props, <String>['fire']);
  });

  testWidgets('a presence change is acknowledged, nobody walks off', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    await tester.pumpWidget(
      stage.app(stageState(presence: AvatarSpecials.outOfScreen)),
    );
    await tester.pump();
    expect(stage.heard.presences, <String>['outOfScreen']);
  });

  testWidgets('under reduced motion a new place is there at once', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester, still: true);
    await tester.pumpWidget(
      stage.app(stageState(scene: AvatarScene.mountainHut), still: true),
    );
    await stage.frames(tester, 2);
    expect(stage.key.currentState!.numberValue('bgRefuge'), 1);
    expect(stage.heard.shown.last, AvatarScene.mountainHut);
  });

  testWidgets('disposed while loading, nothing is left behind', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(stage.app(stageState()));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(stage.heard.shown, isEmpty);
  });
}
