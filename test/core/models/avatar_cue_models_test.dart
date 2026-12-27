import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_cue.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';

void main() {
  group('AvatarScene', () {
    test('the drawn scenes; the campfire is the default', () {
      expect(AvatarScene.drawn, <AvatarScene>[
        AvatarScene.campfire,
        AvatarScene.mountainHut,
        AvatarScene.livingRoom,
        AvatarScene.trainCompartment,
        AvatarScene.library,
        AvatarScene.cafe,
        AvatarScene.beach,
        AvatarScene.forestCabin,
        AvatarScene.deepSpace,
        AvatarScene.greenhouse,
      ]);
      expect(AvatarScene.drawn.toSet(), AvatarScene.values.toSet());
      expect(AvatarScene.defaultScene, AvatarScene.campfire);
    });

    test('onStage: every scene shows itself', () {
      for (final AvatarScene scene in AvatarScene.values) {
        expect(scene.onStage, scene, reason: scene.name);
      }
    });

    test('drawnEvents: what the stage plays in each scene', () {
      for (final AvatarScene scene in AvatarScene.values) {
        expect(scene.drawnEvents, switch (scene) {
          AvatarScene.campfire => <SceneEvent>[
            SceneEvent.flare,
            SceneEvent.owlHoot,
          ],
          AvatarScene.livingRoom => <SceneEvent>[
            SceneEvent.lightsOff,
            SceneEvent.lightsOn,
          ],
          AvatarScene.library => <SceneEvent>[
            SceneEvent.lightning,
            SceneEvent.clockChime,
            SceneEvent.lightsOff,
            SceneEvent.lightsOn,
          ],
          AvatarScene.cafe => <SceneEvent>[SceneEvent.espresso],
          AvatarScene.beach => <SceneEvent>[
            SceneEvent.bigWave,
            SceneEvent.seagulls,
          ],
          AvatarScene.forestCabin => <SceneEvent>[
            SceneEvent.gust,
            SceneEvent.lanternFlicker,
          ],
          AvatarScene.deepSpace => <SceneEvent>[
            SceneEvent.meteor,
            SceneEvent.warp,
            SceneEvent.alienShip,
            SceneEvent.lightsOff,
            SceneEvent.lightsOn,
          ],
          AvatarScene.greenhouse => <SceneEvent>[
            SceneEvent.lightsOff,
            SceneEvent.lightsOn,
          ],
          AvatarScene.mountainHut => <SceneEvent>[
            SceneEvent.flare,
            SceneEvent.gust,
          ],
          AvatarScene.trainCompartment => isEmpty,
        }, reason: scene.name);
      }
    });

    test('rain is valid for both campfire and beach', () {
      expect(
        AvatarScene.campfire.allowedEvents.contains(SceneEvent.rain),
        isTrue,
      );
      expect(AvatarScene.beach.allowedEvents.contains(SceneEvent.rain), isTrue);
    });

    test('the shared events are valid in each scene that lists them', () {
      for (final AvatarScene scene in <AvatarScene>[
        AvatarScene.campfire,
        AvatarScene.beach,
        AvatarScene.cafe,
      ]) {
        expect(scene.allowedEvents, contains(SceneEvent.rain));
      }
      expect(AvatarScene.mountainHut.allowedEvents, contains(SceneEvent.flare));
      expect(AvatarScene.mountainHut.allowedEvents, contains(SceneEvent.bell));
      // the hut snows: it has no rain event
      expect(
        AvatarScene.mountainHut.allowedEvents,
        isNot(contains(SceneEvent.rain)),
      );
      expect(AvatarScene.cafe.allowedEvents, isNot(contains(SceneEvent.bell)));
    });

    test('the v14 scenes: rain everywhere, their own events nowhere else', () {
      const Map<AvatarScene, List<SceneEvent>> own =
          <AvatarScene, List<SceneEvent>>{
            AvatarScene.forestCabin: <SceneEvent>[
              SceneEvent.gust,
              SceneEvent.fireflies,
              SceneEvent.lanternFlicker,
            ],
            AvatarScene.trainCompartment: <SceneEvent>[
              SceneEvent.tunnel,
              SceneEvent.whistle,
              SceneEvent.station,
            ],
            AvatarScene.library: <SceneEvent>[
              SceneEvent.lightning,
              SceneEvent.bookFlutter,
              SceneEvent.clockChime,
            ],
          };
      own.forEach((AvatarScene scene, List<SceneEvent> events) {
        expect(scene.allowedEvents, contains(SceneEvent.rain));
        expect(scene.allowedEvents, containsAll(events));
        for (final AvatarScene other in AvatarScene.values) {
          if (other == scene) {
            continue;
          }
          for (final SceneEvent event in events) {
            expect(
              other.allowedEvents,
              isNot(contains(event)),
              reason: '${other.name} ${event.name}',
            );
          }
        }
      });
    });

    test('a scene does not accept another scene’s events', () {
      expect(
        AvatarScene.livingRoom.allowedEvents.contains(SceneEvent.bigWave),
        isFalse,
      );
    });
  });

  group('AvatarCue', () {
    test('gesture cue carries its gesture', () {
      const AvatarCue cue = AvatarCue.gesture(AvatarGesture.wave);
      expect(
        cue.when(
          change: (_, _) => '',
          gesture: (AvatarGesture g) => g.name,
          sceneEvent: (_) => '',
        ),
        'wave',
      );
    });

    test('scene event cue carries its event', () {
      const AvatarCue cue = AvatarCue.sceneEvent(SceneEvent.tvOn);
      expect(
        cue.when(
          change: (_, _) => '',
          gesture: (_) => '',
          sceneEvent: (SceneEvent e) => e.name,
        ),
        'tvOn',
      );
    });
  });
}
