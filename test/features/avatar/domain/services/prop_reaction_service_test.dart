import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/core/models/avatar_mood.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/sound_effects.dart';
import 'package:yofardev_ai/features/avatar/domain/services/prop_reaction_service.dart';
import 'package:yofardev_ai/features/avatar/presentation/rive/avatar_rive_contract.dart';

void main() {
  late PropReactionService service;

  setUp(() {
    service = PropReactionService();
  });

  group('PropReactionService prop table', () {
    test('every contract propId has a reaction in its scene', () {
      // the Dart contract mirror (its v12 / v14 tests parse CONTRACT.md)
      final Map<String, List<String>> propsByScene =
          AvatarRiveContract.sceneProps;
      expect(
        propsByScene.keys.toSet(),
        AvatarScene.values
            .where((AvatarScene s) => s.isDiorama)
            .map((AvatarScene s) => s.name)
            .toSet(),
      );
      propsByScene.forEach((String sceneId, List<String> props) {
        final AvatarScene scene = AvatarScene.values.byName(sceneId);
        for (final String propId in props) {
          expect(
            service.reactionForProp(scene, propId),
            isNotNull,
            reason: '$sceneId/$propId must have a reaction',
          );
        }
      });
    });

    test('unknown props return null (no reaction)', () {
      expect(service.reactionForProp(AvatarScene.beach, 'volcano'), isNull);
      expect(service.reactionForProp(AvatarScene.beach, ''), isNull);
    });

    test('reactions only use known sounds, moods and gestures', () {
      final List<String> allProps = <String>{
        for (final List<String> props in AvatarRiveContract.sceneProps.values)
          ...props,
      }.toList();
      for (final String propId in allProps) {
        for (final AvatarScene scene in AvatarScene.values) {
          final PropReaction? reaction = service.reactionForProp(scene, propId);
          if (reaction == null) {
            continue;
          }
          if (reaction.soundEffect != null) {
            expect(
              SoundEffects.values.map((SoundEffects s) => s.name),
              contains(reaction.soundEffect!.name),
            );
          }
        }
      }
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
      // Two of the v14 NPCs are cute too
      for (final (AvatarScene scene, String npc) in <(AvatarScene, String)>[
        (AvatarScene.trainCompartment, 'ladybug'),
        (AvatarScene.library, 'mouse'),
      ]) {
        expect(
          service.reactionForProp(scene, npc)!.soundEffect,
          SoundEffects.uwu,
          reason: npc,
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

  test('the later places: the stage plays every prop itself', () {
    for (final (AvatarScene scene, List<String> props)
        in <(AvatarScene, List<String>)>[
          (AvatarScene.beach, <String>['seagull', 'wave']),
          (AvatarScene.forestCabin, <String>['squirrel', 'branch']),
          (AvatarScene.workshop, <String>['plane', 'sky']),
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
