import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';

/// Old v3 photo-background names must map to the nearest scene **when
/// read** — stored chat data is never rewritten.
void main() {
  group('legacy background → scene mapping', () {
    test('indoor backgrounds map to livingRoom', () {
      const List<String> indoor = <String>[
        'bedroom',
        'classroom',
        'office',
        'mall',
        'hallMansion',
        'artGallery',
        'cinema',
        'livingRoom',
        'christmasLivingRoom',
      ];
      for (final String name in indoor) {
        expect(
          sceneFromStoredBackground(name),
          AvatarScene.livingRoom,
          reason: '$name should map to livingRoom',
        );
        expect(
          maybeSceneFromStoredBackground(name),
          isNotNull,
          reason: '$name should be recognized',
        );
      }
    });

    test('nature backgrounds map to campfire', () {
      const List<String> nature = <String>[
        'lake',
        'park',
        'sakuraTrees',
        'japaneseGarden',
        'campfire',
      ];
      for (final String name in nature) {
        expect(
          sceneFromStoredBackground(name),
          AvatarScene.campfire,
          reason: '$name should map to campfire',
        );
      }
    });

    test('water backgrounds map to beach', () {
      const List<String> water = <String>[
        'beach',
        'tropicalIsland',
        'swimmingPool',
      ];
      for (final String name in water) {
        expect(
          sceneFromStoredBackground(name),
          AvatarScene.beach,
          reason: '$name should map to beach',
        );
      }
    });

    test('cafés and restaurants map to cafe', () {
      for (final String name in <String>['restaurant', 'parisianCafe']) {
        expect(
          sceneFromStoredBackground(name),
          AvatarScene.cafe,
          reason: '$name should map to cafe',
        );
      }
    });

    test('night-city backgrounds and the old rooftop map to livingRoom', () {
      for (final String name in <String>[
        'cityscrape',
        'balconyViewOfCityByNight',
        'rooftop',
      ]) {
        expect(
          sceneFromStoredBackground(name),
          AvatarScene.livingRoom,
          reason: '$name should map to livingRoom',
        );
      }
    });

    test('the old seaplane workshop maps to beach', () {
      expect(sceneFromStoredBackground('workshop'), AvatarScene.beach);
    });

    test('snowyMountain maps to mountainHut', () {
      expect(
        sceneFromStoredBackground('snowyMountain'),
        AvatarScene.mountainHut,
      );
    });

    test('library maps to library, forest to forestCabin', () {
      expect(sceneFromStoredBackground('library'), AvatarScene.library);
      expect(maybeSceneFromStoredBackground('library'), AvatarScene.library);
      expect(sceneFromStoredBackground('forest'), AvatarScene.forestCabin);
      expect(maybeSceneFromStoredBackground('forest'), AvatarScene.forestCabin);
    });

    test('urban/space backgrounds map to deepSpace', () {
      const List<String> urban = <String>[
        'deepSpace',
        'street',
        'facadeMansion',
      ];
      for (final String name in urban) {
        expect(
          sceneFromStoredBackground(name),
          AvatarScene.deepSpace,
          reason: '$name should map to deepSpace',
        );
      }
    });

    test('anything unknown falls back to livingRoom', () {
      expect(sceneFromStoredBackground('mountain'), AvatarScene.campfire);
      expect(sceneFromStoredBackground('pirate'), AvatarScene.campfire);
      expect(sceneFromStoredBackground(''), AvatarScene.campfire);
      expect(sceneFromStoredBackground(null), AvatarScene.campfire);
    });

    test('a name copied with its hint is still that scene', () {
      for (final AvatarScene scene in AvatarScene.drawn) {
        expect(
          maybeSceneFromStoredBackground('${scene.name} (${scene.llmHint})'),
          scene,
        );
      }
    });

    test('maybeSceneFromStoredBackground returns null for unknown values', () {
      expect(maybeSceneFromStoredBackground('mountain'), isNull);
      expect(maybeSceneFromStoredBackground(''), isNull);
      expect(maybeSceneFromStoredBackground(null), isNull);
      expect(maybeSceneFromStoredBackground('beach'), AvatarScene.beach);
    });

    test('every current scene name maps to itself', () {
      for (final AvatarScene scene in AvatarScene.values) {
        expect(sceneFromStoredBackground(scene.name), scene);
      }
    });
  });

  group('Chat.avatar JSON legacy mapping', () {
    test('fromJson maps a place the app no longer has', () {
      Avatar read(Object? name) =>
          Avatar.fromJson(<String, dynamic>{'background': name});
      expect(read('rooftop').background, AvatarScene.livingRoom);
      expect(read('workshop').background, AvatarScene.beach);
      expect(read('cafe').background, AvatarScene.cafe);
      expect(read('nowhere').background, AvatarScene.defaultScene);
      expect(read(null).background, AvatarScene.defaultScene);
      expect(
        const Avatar(background: AvatarScene.library).toJson()['background'],
        'library',
      );
    });

    test('fromMap maps a legacy background name to a scene', () {
      final Avatar avatar = Avatar.fromMap(<String, dynamic>{
        'background': 'bedroom',
        'top': 'beanie',
        'bottom': 'pinkHoodie',
        'glasses': 'glasses',
        'specials': 'onScreen',
        'costume': 'none',
      });
      expect(avatar.background, AvatarScene.livingRoom);
    });

    test('fromMap falls back to the campfire for unknown backgrounds', () {
      final Avatar avatar = Avatar.fromMap(<String, dynamic>{
        'background': 'pirate',
        'top': 'noHat',
        'bottom': 'pinkHoodie',
        'glasses': 'glasses',
        'specials': 'onScreen',
        'costume': 'none',
      });
      expect(avatar.background, AvatarScene.campfire);
    });
  });

  group('AvatarConfig legacy mapping', () {
    test('fromMap maps recognized legacy names, keeps unknown as null', () {
      final AvatarConfig legacy = AvatarConfig.fromMap(<String, dynamic>{
        'background': 'swimmingPool',
      });
      expect(legacy.background, AvatarScene.beach);

      final AvatarConfig unknown = AvatarConfig.fromMap(<String, dynamic>{
        'background': 'narnia',
      });
      expect(unknown.background, isNull);
    });

    test('the JSON converter applies the same mapping', () {
      expect(
        const SceneNameConverter().fromJson('japaneseGarden'),
        AvatarScene.campfire,
      );
      expect(const SceneNameConverter().fromJson('narnia'), isNull);
      expect(const SceneNameConverter().toJson(AvatarScene.beach), 'beach');
    });
  });
}
