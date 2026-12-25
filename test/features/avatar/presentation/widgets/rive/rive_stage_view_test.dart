// ftest:isolate (loads the real .riv: the native library starts once per isolate)
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rive/rive.dart' show Factory;
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life.dart';
import 'package:yofardev_ai/features/avatar/presentation/bloc/avatar_state.dart';
import 'package:yofardev_ai/features/avatar/presentation/rive/mouth_anchor_source.dart';
import 'package:yofardev_ai/features/avatar/presentation/widgets/rive/rive_stage_view.dart';

const Size _phone = Size(390, 844);

class _Heard {
  final List<AvatarScene> shown = <AvatarScene>[];
  final List<String> props = <String>[];
  final List<String> zones = <String>[];
  final List<String> presences = <String>[];
  int gestures = 0;
  int below = 0;
  final List<String> sounds = <String>[];
  final List<bool> tunnels = <bool>[];
}

AvatarState _state({
  AvatarScene scene = AvatarScene.campfire,
  AvatarGesture gesture = AvatarGesture.nod,
  int seq = 0,
  AvatarSpecials presence = AvatarSpecials.onScreen,
  AvatarCostume costume = AvatarCostume.none,
}) =>
    AvatarState(
      avatar: Avatar(costume: costume),
      avatarConfig: const AvatarConfig(),
    ).copyWith(
      scene: scene,
      gestureEvent: (gesture: gesture, seq: seq),
      presence: presence,
    );

void main() {
  late _Heard heard;
  late MouthAnchorSource mouth;
  final GlobalKey<RiveStageViewState> key = GlobalKey<RiveStageViewState>();

  setUp(() {
    heard = _Heard();
    mouth = MouthAnchorSource();
  });
  tearDown(() => mouth.dispose());

  Widget app(AvatarState state, {bool still = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => heard.below++,
            ),
          ),
          Positioned.fill(
            child: RiveStageView(
              key: key,
              avatarState: state,
              phase: TalkingPhase.idle,
              life: StageLife(seed: 3),
              riveFactory: Factory.flutter,
              mouthAnchor: mouth,
              onSceneShown: heard.shown.add,
              onPropTapped: heard.props.add,
              onSound: heard.sounds.add,
              onTunnel: heard.tunnels.add,
              onAvatarTapped: heard.zones.add,
              onPresenceDone: heard.presences.add,
              onGestureDone: () => heard.gestures++,
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> frames(WidgetTester tester, int count) async {
    for (int i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 33));
    }
  }

  Future<void> mount(
    WidgetTester tester, {
    AvatarState? state,
    Size size = _phone,
    bool still = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(state ?? _state(), still: still));
    for (int i = 0; i < 100 && !key.currentState!.loaded; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(key.currentState!.loaded, isTrue);
    await frames(tester, 3);
  }

  /// Where the place's artboard point [p] is on a stage [size] big.
  Offset onScreen(Offset p, Size size) {
    const Offset centre = Offset(416, 624);
    final double k = size.width / 832 > size.height / 1248
        ? size.width / 832
        : size.height / 1248;
    final Offset art =
        centre + (p - centre) * 1.05 + Offset(RiveStageView.cadreFor(size), 0);
    return size.center(Offset.zero) + (art - centre) * k;
  }

  testWidgets('loads, shows its place once and has every name it writes', (
    WidgetTester tester,
  ) async {
    await mount(tester);
    final RiveStageViewState view = key.currentState!;
    expect(heard.shown, <AvatarScene>[AvatarScene.campfire]);
    await tester.tapAt(onScreen(const Offset(660, 700), _phone));
    await frames(tester, 30);
    await tester.tapAt(onScreen(const Offset(660, 700), _phone));
    await frames(tester, 30);
    expect(view.missing, isEmpty);
    expect(view.numberValue('cadre'), closeTo(-79.0, 0.5));
    expect(view.numberValue('bgRefuge'), 0);
  });

  testWidgets('reports the lips, not the head pivot', (
    WidgetTester tester,
  ) async {
    await mount(tester, still: true);
    expect(mouth.anchor.value!.dx, closeTo(423, 4));
    expect(mouth.anchor.value!.dy, closeTo(752, 6));
  });

  testWidgets('a new place reaches the file and is announced once', (
    WidgetTester tester,
  ) async {
    await mount(tester);
    await tester.pumpWidget(app(_state(scene: AvatarScene.mountainHut)));
    await frames(tester, 60);
    final RiveStageViewState view = key.currentState!;
    expect(view.numberValue('bgRefuge'), closeTo(1, 0.01));
    expect(view.numberValue('cadre'), closeTo(0, 0.01));
    expect(heard.shown, <AvatarScene>[
      AvatarScene.campfire,
      AvatarScene.mountainHut,
    ]);
    // the fire is not there any more
    await tester.tapAt(onScreen(const Offset(660, 700), _phone));
    await frames(tester, 3);
    expect(heard.props, isEmpty);
  });

  testWidgets('every costume reaches the file, which has every name written', (
    WidgetTester tester,
  ) async {
    await mount(tester, state: _state(costume: AvatarCostume.batman));
    final RiveStageViewState view = key.currentState!;
    expect(view.numberValue('tenue_corps'), 1, reason: 'dressed at load');
    expect(heard.sounds, isNot(contains('cloth')));

    for (final (AvatarCostume costume, double body, double space)
        in <(AvatarCostume, double, double)>[
          (AvatarCostume.robocop, 2, 0),
          (AvatarCostume.singularity, 0, 1),
          (AvatarCostume.batman, 1, 0),
          (AvatarCostume.none, 0, 0),
        ]) {
      heard.sounds.clear();
      await tester.pumpWidget(app(_state(costume: costume)));
      await frames(tester, 60);
      expect(view.numberValue('tenue_corps'), body, reason: costume.name);
      expect(view.numberValue('tenue_espace'), space, reason: costume.name);
      expect(
        heard.sounds.where((String s) => s == 'cloth'),
        hasLength(1),
        reason: costume.name,
      );
    }
    expect(view.missing, isEmpty);
  });

  testWidgets('a wave raises the arm, then ends once', (
    WidgetTester tester,
  ) async {
    await mount(tester);
    await tester.pumpWidget(app(_state(gesture: AvatarGesture.wave, seq: 1)));
    await frames(tester, 5);
    expect(key.currentState!.waveValue, isTrue);
    await frames(tester, 90);
    expect(key.currentState!.waveValue, isFalse);
    expect(heard.gestures, 1);
  });

  testWidgets('the gesture already in the state at load is not played', (
    WidgetTester tester,
  ) async {
    await mount(tester, state: _state(gesture: AvatarGesture.wave, seq: 4));
    await frames(tester, 90);
    expect(heard.gestures, 0);
  });

  for (final Size size in const <Size>[
    _phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets('a tap on the fire, the owl and the head at $size', (
      WidgetTester tester,
    ) async {
      await mount(tester, size: size);
      await tester.tapAt(onScreen(const Offset(660, 700), size));
      await tester.pump();
      expect(heard.props, <String>['fire']);
      // the owl is above the screen in landscape
      if (size.height > size.width) {
        await tester.tapAt(onScreen(const Offset(640, 340), size));
        await tester.pump();
        expect(heard.props, <String>['fire', 'owl']);
      }
      final double k = size.width / 832 > size.height / 1248
          ? size.width / 832
          : size.height / 1248;
      await tester.tapAt(
        size.center(Offset.zero) + const Offset(0, 650 - 624) * k,
      );
      await tester.pump();
      expect(heard.zones, <String>['head']);
      expect(heard.below, 0);
    });
  }

  for (final Size size in const <Size>[
    _phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets('a tap on the lamp and the cat at $size', (
      WidgetTester tester,
    ) async {
      await mount(
        tester,
        state: _state(scene: AvatarScene.livingRoom),
        size: size,
      );
      final RiveStageViewState view = key.currentState!;
      final double k = size.width / 832 > size.height / 1248
          ? size.width / 832
          : size.height / 1248;
      Future<void> tap(Offset art) async {
        final Offset at =
            size.center(Offset.zero) + (art - const Offset(416, 624)) * k;
        // both must be on screen, whatever its shape
        expect((Offset.zero & size).contains(at), isTrue);
        await tester.tapAt(at);
        await frames(tester, 20);
      }

      expect(view.numberValue('cadre'), closeTo(0, 0.01));
      expect(view.numberValue('salonLampe'), 1);
      await tap(const Offset(150, 620));
      expect(heard.props, <String>['lamp']);
      expect(view.numberValue('salonLampe'), closeTo(0, .01));
      await tap(const Offset(655, 725));
      expect(heard.props, <String>['lamp', 'cat']);
      expect(view.numberValue('salonChatTete'), greaterThan(.9));
      expect(heard.sounds, <String>['lamp', 'purr']);
      expect(heard.zones, isEmpty);
      expect(heard.below, 0);
      expect(view.missing, isEmpty);
    });
  }

  for (final Size size in const <Size>[
    _phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets('the curtains at $size', (WidgetTester tester) async {
      await mount(
        tester,
        state: _state(scene: AvatarScene.trainCompartment),
        size: size,
      );
      final RiveStageViewState view = key.currentState!;
      final double k = size.width / 832 > size.height / 1248
          ? size.width / 832
          : size.height / 1248;
      Future<void> tap(Offset art) async {
        final Offset at =
            size.center(Offset.zero) + (art - const Offset(416, 624)) * k;
        expect((Offset.zero & size).contains(at), isTrue);
        await tester.tapAt(at);
        await frames(tester, 20);
      }

      expect(view.numberValue('cadre'), closeTo(0, 0.01));
      expect(view.numberValue('bgTrain'), 1);
      expect(view.numberValue('trainRideau'), 0);
      // the landscape is not a prop
      await tap(const Offset(400, 480));
      expect(heard.props, isEmpty);
      await tap(const Offset(660, 500));
      expect(heard.props, <String>['curtain']);
      expect(view.numberValue('trainRideau'), 4);
      // drawn, they are touched all across the window, not through the head
      await tap(const Offset(416, 650));
      expect(heard.zones, <String>['head']);
      expect(view.numberValue('trainRideau'), 4);
      await tap(const Offset(400, 480));
      expect(heard.props, <String>['curtain', 'curtain']);
      expect(view.numberValue('trainRideau'), 0);
      await tap(const Offset(170, 500));
      expect(view.numberValue('trainRideau'), 4);
      expect(heard.sounds, <String>['curtain', 'curtain', 'curtain']);
      expect(view.missing, isEmpty);
    });
  }

  testWidgets('the tunnel is reported once at each end, also when the place '
      'changes inside', (WidgetTester tester) async {
    await mount(tester, state: _state(scene: AvatarScene.trainCompartment));
    final RiveStageViewState view = key.currentState!..startTunnel();
    await frames(tester, 330);
    expect(heard.tunnels, <bool>[true, false]);
    expect(view.numberValue('trainNoir'), lessThan(.2));
    view.startTunnel();
    await frames(tester, 100);
    expect(heard.tunnels, <bool>[true, false, true]);
    expect(view.numberValue('trainNoir'), greaterThan(.9));
    await tester.pumpWidget(app(_state()));
    await frames(tester, 3);
    expect(heard.tunnels, <bool>[true, false, true, false]);
    expect(view.missing, isEmpty);
  });

  testWidgets('reduced motion: the tunnel never comes', (
    WidgetTester tester,
  ) async {
    await mount(
      tester,
      state: _state(scene: AvatarScene.trainCompartment),
      still: true,
    );
    key.currentState!.startTunnel();
    await frames(tester, 100);
    expect(heard.tunnels, isEmpty);
    expect(key.currentState!.numberValue('trainTunnel'), 0);
  });

  testWidgets('touchProp moves the prop without reporting a tap', (
    WidgetTester tester,
  ) async {
    await mount(tester, state: _state(scene: AvatarScene.livingRoom));
    final RiveStageViewState view = key.currentState!..touchProp('lamp');
    await frames(tester, 20);
    expect(view.numberValue('salonLampe'), closeTo(0, .01));
    expect(heard.sounds, <String>['lamp']);
    expect(heard.props, isEmpty);
    // not in this place
    view.touchProp('owl');
    await frames(tester, 20);
    expect(heard.sounds, <String>['lamp']);
  });

  testWidgets('a tap elsewhere goes through', (WidgetTester tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(30, 200));
    await tester.pump();
    expect(heard.below, 1);
    expect(heard.props, isEmpty);
    expect(heard.zones, isEmpty);
  });

  testWidgets('a rub in the fire is announced once', (
    WidgetTester tester,
  ) async {
    await mount(tester);
    await tester.dragFrom(
      onScreen(const Offset(660, 650), _phone),
      const Offset(0, 120),
    );
    await tester.pump();
    expect(heard.props, <String>['fire']);
  });

  testWidgets('a presence change is acknowledged, nobody walks off', (
    WidgetTester tester,
  ) async {
    await mount(tester);
    await tester.pumpWidget(app(_state(presence: AvatarSpecials.outOfScreen)));
    await tester.pump();
    expect(heard.presences, <String>['outOfScreen']);
  });

  testWidgets('under reduced motion a new place is there at once', (
    WidgetTester tester,
  ) async {
    await mount(tester, still: true);
    await tester.pumpWidget(
      app(_state(scene: AvatarScene.rooftop), still: true),
    );
    await frames(tester, 2);
    expect(key.currentState!.numberValue('bgToits'), 1);
    expect(heard.shown.last, AvatarScene.rooftop);
  });

  testWidgets('disposed while loading, nothing is left behind', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(app(_state()));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(heard.shown, isEmpty);
  });
}
