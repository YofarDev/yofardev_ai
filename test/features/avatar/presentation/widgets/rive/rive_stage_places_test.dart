// ftest:isolate (loads the real .riv: the native library starts once per isolate)
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/presentation/widgets/rive/rive_stage_view.dart';

import '../../../../../support/stage_harness.dart';

/// The places whose pictures are loaded when they are wanted.
const List<AvatarScene> _loadedLater = <AvatarScene>[
  AvatarScene.library,
  AvatarScene.cafe,
  AvatarScene.beach,
  AvatarScene.forestCabin,
  AvatarScene.deepSpace,
  AvatarScene.greenhouse,
];

/// Where [p], in an indoor place's own px, is on the phone.
Offset _onPlace(Offset p) =>
    phone.center(Offset.zero) +
    (p - const Offset(416, 624)) * 1.05 * (844 / 1248);

void main() {
  late StageHarness stage;
  setUp(() => stage = StageHarness());
  tearDown(() => stage.dispose());

  for (final Size size in const <Size>[
    phone,
    Size(844, 390),
    Size(1024, 1366),
  ]) {
    testWidgets(
      'the hut and the later places: every prop answers a tap at $size',
      (WidgetTester tester) async {
        await stage.mount(tester, size: size);
        final RiveStageViewState view = stage.key.currentState!;
        final double k = size.width / 832 > size.height / 1248
            ? size.width / 832
            : size.height / 1248;
        final List<String> outside = <String>[];
        for (final AvatarScene scene in <AvatarScene>[
          AvatarScene.mountainHut,
          ..._loadedLater,
        ]) {
          await stage.go(tester, scene);
          final StagePlace place = StagePlace.values.byName(scene.name);
          for (final MapEntry<StageTouch, Rect> zone
              in RiveStageView.zones[place]!.entries) {
            // the middle, else the nearest corner the avatar does not hide
            final Rect inner = zone.value.deflate(12);
            final Offset? at =
                <Offset>[
                      inner.center,
                      inner.centerLeft + const Offset(150, 0),
                      inner.topCenter,
                      inner.bottomCenter,
                      inner.centerRight,
                      inner.topLeft,
                      inner.bottomLeft,
                    ]
                    .where(
                      (Offset p) =>
                          !RiveStageView.headZone.contains(p) &&
                          !RiveStageView.bodyZone.contains(p),
                    )
                    .map(
                      // the hut's props are in its own px: it slides
                      (Offset p) => place == StagePlace.mountainHut
                          ? stage.onScreen(p, size, place)
                          : size.center(Offset.zero) +
                                (p - const Offset(416, 624)) * k,
                    )
                    .where((Offset p) => (Offset.zero & size).contains(p))
                    .firstOrNull;
            final String name = '${scene.name}/${zone.key.name}';
            if (at == null) {
              outside.add(name);
              continue;
            }
            stage.heard.props.clear();
            stage.heard.sounds.clear();
            await tester.tapAt(at);
            await stage.frames(tester, 6);
            expect(stage.heard.props, <String>[zone.key.name], reason: name);
            if (!<StageTouch>{
              StageTouch.storm,
              StageTouch.wave,
              StageTouch.planet,
              StageTouch.sun,
            }.contains(zone.key)) {
              expect(stage.heard.sounds, isNotEmpty, reason: name);
            }
          }
          expect(view.missing, isEmpty, reason: scene.name);
        }
        expect(stage.heard.zones, isEmpty);
        // lying down, a phone does not show the top of the pictures
        expect(
          outside,
          size.width > size.height
              ? <String>[
                  'forestCabin/squirrel',
                  'forestCabin/branch',
                  'deepSpace/lamp',
                  'deepSpace/planet',
                  'greenhouse/lamp',
                ]
              : isEmpty,
        );
        await stage.drain(tester);
      },
    );
  }

  testWidgets('a hidden campfire is left alone, then burns again', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    final RiveStageViewState view = stage.key.currentState!;
    List<double?> flame() => <double?>[
      for (final String name in <String>['feu_ra', 'feu_e3y', 'hibou_y'])
        view.numberValue(name),
    ];
    final List<double?> burning = flame();
    await stage.frames(tester, 30);
    expect(flame(), isNot(burning));

    for (final AvatarScene scene in <AvatarScene>[
      AvatarScene.library,
      AvatarScene.mountainHut,
    ]) {
      await stage.go(tester, scene);
      expect(view.numberValue('bgFeu'), 0, reason: scene.name);
      final List<double?> hidden = flame();
      await stage.frames(tester, 30);
      expect(flame(), hidden, reason: scene.name);
    }

    await stage.go(tester, AvatarScene.campfire);
    expect(view.numberValue('bgFeu'), 1);
    final List<double?> back = flame();
    await stage.frames(tester, 30);
    expect(flame(), isNot(back));
    await stage.drain(tester);
  });

  testWidgets('a finger wipes the café window where it goes', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    await stage.go(tester, AvatarScene.cafe);
    final RiveStageViewState view = stage.key.currentState!;
    expect(view.numberValue('cafeBuee0'), greaterThan(.7));
    final TestGesture finger = await tester.startGesture(
      _onPlace(const Offset(307, 206)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    // one jump: the glass between the two points is wiped too
    await finger.moveTo(_onPlace(const Offset(510, 206)));
    await finger.moveTo(_onPlace(const Offset(517, 206)));
    await tester.pump(const Duration(milliseconds: 16));
    await finger.up();
    await stage.frames(tester, 20);
    for (int i = 0; i < 4; i++) {
      expect(view.numberValue('cafeBuee$i'), lessThan(.25), reason: '$i');
    }
    expect(view.numberValue('cafeBuee20'), greaterThan(.7));
    expect(stage.heard.props, <String>['window']);
    expect(stage.heard.below, 0);
    await stage.drain(tester);
  });

  testWidgets('the avatar is in front of the sea', (WidgetTester tester) async {
    await stage.mount(tester);
    await stage.go(tester, AvatarScene.beach);
    await tester.tapAt(
      phone.center(Offset.zero) + const Offset(0, 850 - 624) * (844 / 1248),
    );
    await tester.pump();
    expect(stage.heard.zones, <String>['body']);
    expect(stage.heard.props, isEmpty);
    await stage.drain(tester);
  });

  testWidgets('a quick change of mind ends in the last place asked for', (
    WidgetTester tester,
  ) async {
    await stage.mount(tester);
    for (final AvatarScene scene in _loadedLater) {
      await tester.pumpWidget(stage.app(stageState(scene: scene)));
      await tester.pump(const Duration(milliseconds: 33));
    }
    await stage.go(tester, AvatarScene.campfire);
    await stage.go(tester, AvatarScene.beach);
    final RiveStageViewState view = stage.key.currentState!;
    expect(view.numberValue('bgPlage'), 1);
    expect(view.numberValue('bgCafe') ?? 0, 0);
    expect(view.missing, isEmpty);
    await stage.drain(tester);
  });
}
