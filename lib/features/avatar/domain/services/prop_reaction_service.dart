import '../../../../core/models/avatar_gesture.dart';
import '../../../../core/models/avatar_mood.dart';
import '../../../../core/models/avatar_scene.dart';
import '../../../../core/models/sound_effects.dart';

/// A local reaction to a tap: at most a mood change, a gesture and a sound
/// effect. Taps never call the LLM and never touch chat history.
class PropReaction {
  const PropReaction({this.mood, this.gesture, this.soundEffect});

  final AvatarMood? mood;
  final AvatarGesture? gesture;
  final SoundEffects? soundEffect;
}

/// Mapping table from every `propId` (per scene) and avatar tap
/// zone to its local reaction.
class PropReactionService {
  PropReaction? reactionForProp(AvatarScene scene, String propId) {
    return _propReactions['${scene.name}/$propId'];
  }

  PropReaction? reactionForZone(String zone) => _zoneReactions[zone];

  /// Keyed by `<sceneId>/<propId>` (a `StageTouch` name).
  static const Map<String, PropReaction> _propReactions =
      <String, PropReaction>{
        // livingRoom
        // the lamp's click and the cat's purr come from the stage
        'livingRoom/lamp': PropReaction(),
        'livingRoom/tv': PropReaction(
          gesture: AvatarGesture.laugh,
          soundEffect: SoundEffects.crowdLaughing,
        ),
        'livingRoom/cat': PropReaction(mood: AvatarMood.happy),
        'livingRoom/plant': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.magicWand,
        ),
        // campfire
        'campfire/fire': PropReaction(
          mood: AvatarMood.happy,
          gesture: AvatarGesture.nod,
        ),
        'campfire/tent': PropReaction(gesture: AvatarGesture.shrug),
        // the owl answers with its own hoot, from the stage
        'campfire/owl': PropReaction(gesture: AvatarGesture.think),
        'campfire/sky': PropReaction(mood: AvatarMood.sad),
        // beach
        'beach/crab': PropReaction(
          gesture: AvatarGesture.shrug,
          soundEffect: SoundEffects.uwu,
        ),
        'beach/umbrella': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.frenchTheme,
        ),
        // the gull and the waves are heard from the stage
        'beach/seagull': PropReaction(gesture: AvatarGesture.nod),
        'beach/wave': PropReaction(mood: AvatarMood.happy),
        // deepSpace
        'deepSpace/planet': PropReaction(gesture: AvatarGesture.think),
        'deepSpace/lamp': PropReaction(),
        'deepSpace/ufo': PropReaction(
          mood: AvatarMood.surprised,
          soundEffect: SoundEffects.magicWand,
        ),
        'deepSpace/rubberDuck': PropReaction(
          gesture: AvatarGesture.laugh,
          soundEffect: SoundEffects.uwu,
        ),
        // cafe
        'cafe/cup': PropReaction(mood: AvatarMood.happy),
        // it waits for its coffee, which a mood would cover
        'cafe/espresso': PropReaction(),
        'cafe/window': PropReaction(gesture: AvatarGesture.think),
        'cafe/fish': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.uwu,
        ),
        // mountainHut
        'mountainHut/fire': PropReaction(
          mood: AvatarMood.happy,
          gesture: AvatarGesture.nod,
        ),
        // the kettle and the wind are heard from the stage, where the avatar
        // looks at them: a mood would cover its face
        'mountainHut/kettle': PropReaction(),
        'mountainHut/gust': PropReaction(gesture: AvatarGesture.think),
        'mountainHut/stove': PropReaction(
          mood: AvatarMood.happy,
          gesture: AvatarGesture.thumbsUp,
        ),
        'mountainHut/window': PropReaction(gesture: AvatarGesture.think),
        'mountainHut/dog': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.uwu,
        ),
        'mountainHut/bell': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.christmasBells,
        ),
        // forestCabin
        'forestCabin/lantern': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.magicWand,
        ),
        'forestCabin/pinwheel': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.whoosh,
        ),
        // the squirrel's run and the leaves are heard from the stage, where the
        // avatar looks for it: a mood would cover its face
        'forestCabin/squirrel': PropReaction(),
        'forestCabin/branch': PropReaction(),
        'forestCabin/woodpile': PropReaction(gesture: AvatarGesture.thumbsUp),
        // trainCompartment
        // the curtain's sound comes from the stage
        'trainCompartment/curtain': PropReaction(),
        'trainCompartment/window': PropReaction(gesture: AvatarGesture.think),
        'trainCompartment/lamp': PropReaction(soundEffect: SoundEffects.whoosh),
        'trainCompartment/suitcase': PropReaction(gesture: AvatarGesture.shrug),
        'trainCompartment/ladybug': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.uwu,
        ),
        // library
        'library/book': PropReaction(gesture: AvatarGesture.think),
        'library/globe': PropReaction(
          mood: AvatarMood.happy,
          soundEffect: SoundEffects.whoosh,
        ),
        // the lamp's click and the clock's chime come from the stage
        'library/lamp': PropReaction(),
        'library/clock': PropReaction(gesture: AvatarGesture.nod),
        'library/storm': PropReaction(mood: AvatarMood.surprised),
        'library/mouse': PropReaction(
          mood: AvatarMood.surprised,
          soundEffect: SoundEffects.uwu,
        ),
        // greenhouse
        'greenhouse/lamp': PropReaction(),
        'greenhouse/plant': PropReaction(mood: AvatarMood.happy),
        'greenhouse/water': PropReaction(),
      };

  static const Map<String, PropReaction>
  _zoneReactions = <String, PropReaction>{
    // A pat on the head is welcome; a poke in the body gets a shrug.
    'head': PropReaction(mood: AvatarMood.happy, soundEffect: SoundEffects.uwu),
    'body': PropReaction(
      gesture: AvatarGesture.shrug,
      soundEffect: SoundEffects.whoosh,
    ),
  };
}
