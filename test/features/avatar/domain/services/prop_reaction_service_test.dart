import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/avatar_mood.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/sound_effects.dart';
import 'package:yofardev_ai/features/avatar/domain/services/prop_reaction_service.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/presentation/widgets/rive/rive_stage_view.dart';

void main() {
  late PropReactionService service;

  setUp(() {
    service = PropReactionService();
  });

  group('PropReactionService prop table', () {
    test('everything that can be touched has a reaction in its scene', () {
      RiveStageView.zones.forEach((
        StagePlace place,
        Map<StageTouch, Rect> zones,
      ) {
        for (final StageTouch touch in zones.keys) {
          // The sun has none on purpose: the whole place answers.
          if (touch == StageTouch.sun) continue;
          expect(
            service.reactionForProp(
              AvatarScene.values.byName(place.name),
              touch.name,
            ),
            isNotNull,
            reason: '${place.name}/${touch.name} must have a reaction',
          );
        }
      });
    });

    test('unknown props return null (no reaction)', () {
      expect(service.reactionForProp(AvatarScene.beach, 'volcano'), isNull);
      expect(service.reactionForProp(AvatarScene.beach, ''), isNull);
    });

    test('a few spot checks', () {
      expect(
        service.reactionForProp(AvatarScene.livingRoom, 'tv')!.gesture,
        AvatarGesture.laugh,
      );
      expect(
        service.reactionForProp(AvatarScene.campfire, 'sky')!.mood,
        AvatarMood.sad,
      );
      expect(
        service.reactionForProp(AvatarScene.deepSpace, 'ufo')!.mood,
        AvatarMood.surprised,
      );
      // Two of the animals are cute too
      for (final (AvatarScene scene, String animal) in <(AvatarScene, String)>[
        (AvatarScene.trainCompartment, 'ladybug'),
        (AvatarScene.library, 'mouse'),
      ]) {
        expect(
          service.reactionForProp(scene, animal)!.soundEffect,
          SoundEffects.uwu,
          reason: animal,
        );
      }
    });
  });

  test('the living room: the stage plays the lamp and the purr itself', () {
    final PropReaction lamp = service.reactionForProp(
      AvatarScene.livingRoom,
      'lamp',
    )!;
    expect(lamp.soundEffect, isNull);
    final PropReaction cat = service.reactionForProp(
      AvatarScene.livingRoom,
      'cat',
    )!;
    expect(cat.mood, AvatarMood.happy);
    expect(cat.soundEffect, isNull);
  });

  test('the train: the stage plays the curtain itself', () {
    final PropReaction curtain = service.reactionForProp(
      AvatarScene.trainCompartment,
      'curtain',
    )!;
    expect(curtain.soundEffect, isNull);
    expect(curtain.gesture, isNull);
  });

  test('the avatar plays the coffee and the kettle: no mood covers them', () {
    for (final (AvatarScene scene, String prop) in <(AvatarScene, String)>[
      (AvatarScene.cafe, 'espresso'),
      (AvatarScene.mountainHut, 'kettle'),
    ]) {
      final PropReaction reaction = service.reactionForProp(scene, prop)!;
      expect(reaction.mood, isNull, reason: prop);
      expect(reaction.gesture, isNull, reason: prop);
    }
  });

  test('the later places: the stage plays every prop itself', () {
    for (final (AvatarScene scene, List<String> props)
        in <(AvatarScene, List<String>)>[
          (AvatarScene.beach, <String>['seagull', 'wave']),
          (AvatarScene.forestCabin, <String>['squirrel', 'branch']),
          (AvatarScene.greenhouse, <String>['lamp', 'plant', 'water']),
        ]) {
      for (final String prop in props) {
        final PropReaction? reaction = service.reactionForProp(scene, prop);
        expect(reaction, isNotNull, reason: '${scene.name}/$prop');
        expect(reaction!.soundEffect, isNull, reason: '${scene.name}/$prop');
      }
    }
  });

  group('PropReactionService avatar zones', () {
    test('head and body both react', () {
      expect(service.reactionForZone('head'), isNotNull);
      expect(service.reactionForZone('body'), isNotNull);
    });

    test('unknown zones return null', () {
      expect(service.reactionForZone('foot'), isNull);
      expect(service.reactionForZone(''), isNull);
    });
  });
}
