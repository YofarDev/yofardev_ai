import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rive/rive.dart' show Factory;
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/presentation/bloc/avatar_state.dart';
import 'package:yofardev_ai/features/avatar/presentation/rive/mouth_anchor_source.dart';
import 'package:yofardev_ai/features/avatar/presentation/widgets/rive/rive_stage_view.dart';

const Size phone = Size(390, 844);

/// What a stage told the app.
class Heard {
  final List<AvatarScene> shown = <AvatarScene>[];
  final List<String> props = <String>[];
  final List<String> zones = <String>[];
  final List<String> presences = <String>[];
  int gestures = 0;
  int below = 0;
  final List<String> sounds = <String>[];
  final List<bool> tunnels = <bool>[];
}

AvatarState stageState({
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

/// A `RiveStageView` on its own, with the real file.
class StageHarness {
  final Heard heard = Heard();
  final MouthAnchorSource mouth = MouthAnchorSource();
  final GlobalKey<RiveStageViewState> key = GlobalKey<RiveStageViewState>();

  void dispose() => mouth.dispose();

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
    Size size = phone,
    bool still = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(state ?? stageState(), still: still));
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
  Offset onScreen(
    Offset p,
    Size size, [
    StagePlace place = StagePlace.campfire,
  ]) {
    const Offset centre = Offset(416, 624);
    final double k = size.width / 832 > size.height / 1248
        ? size.width / 832
        : size.height / 1248;
    final Offset art =
        centre +
        (p - centre) * 1.05 +
        Offset(RiveStageView.cadreFor(size, place), 0);
    return size.center(Offset.zero) + (art - centre) * k;
  }

  /// Closes the stage, which stops the loading and freeing of its pictures (one
  /// at a time, dozens for some places).
  ///
  /// Lets the pictures still being decoded arrive, then empties the static list
  /// Rive's Flutter factory keeps them in. The next file waits for that list,
  /// and a future made in this test's fake zone never answers in another one.
  ///
  /// Never awaited with the clock stopped: on a busy machine a picture still
  /// being decoded would then hang the test until its ten-minute timeout.
  Future<void> drain(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    bool drained = false;
    for (int i = 0; i < 1000 && !(drained && i >= 30); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 33));
      if (i == 29) {
        unawaited(
          Factory.flutter
              // ignore: invalid_use_of_internal_member
              .completedDecodingFile(true)
              .then((_) => drained = true),
        );
      }
    }
    expect(drained, isTrue, reason: 'pictures still being decoded');
  }

  /// Goes to [scene] and waits for its pictures and for the cross-fade.
  Future<void> go(WidgetTester tester, AvatarScene scene) async {
    await tester.pumpWidget(app(stageState(scene: scene)));
    for (int i = 0; i < 200 && heard.shown.lastOrNull != scene; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 33));
    }
    expect(heard.shown.last, scene);
  }
}
