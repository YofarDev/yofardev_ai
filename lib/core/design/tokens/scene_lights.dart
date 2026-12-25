import 'dart:ui' show Color;

import '../../models/avatar_scene.dart';
import '../../models/performance/light_rig.dart';
import 'app_palette.dart';

/// The light rig of each scene: the single Dart mirror of
/// `rive/tools/art_bible.py` `SCENES` (a Python test keeps `AppPalette` equal
/// to it). The key direction is a viewer-space vector, `cos`/`sin` of the art
/// bible's angle rounded to 3 digits. The UI reads this static rig, never the
/// flicker (`ScenePalette.glassTint` / `captionInk`).
abstract final class SceneLights {
  static const double _rimIntensity = 0.35;
  static const double _ambientAmount = 0.35;

  /// How far the key and ambient colours lean toward [AppPalette.dayKey] /
  /// [AppPalette.dayAmbient] at full daylight.
  static const double dayLean = 0.35;

  /// The rig of [scene] at the time of day [daylight] (0 night .. 1 day):
  /// the key and ambient colours lean [dayLean] × daylight toward neutral
  /// day light; everything else, and deep space, stays the night rig.
  static LightRig at(AvatarScene scene, double daylight) {
    final LightRig night = of(scene);
    final double t = daylight.isNaN ? 0 : daylight.clamp(0.0, 1.0) * dayLean;
    if (t == 0 || scene == AvatarScene.deepSpace) {
      return night;
    }
    return night.copyWith(
      keyColor: Color.lerp(
        Color(night.keyColor),
        AppPalette.dayKey,
        t,
      )!.toARGB32(),
      ambientColor: Color.lerp(
        Color(night.ambientColor),
        AppPalette.dayAmbient,
        t,
      )!.toARGB32(),
    );
  }

  static LightRig of(AvatarScene scene) {
    return switch (scene) {
      AvatarScene.livingRoom => LightRig(
        keyColor: AppPalette.livingRoomKey.toARGB32(),
        keyIntensity: 0.85,
        keyX: -0.737,
        keyY: 0.675,
        rimColor: AppPalette.livingRoomRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.livingRoomAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.livingRoomFog.toARGB32(),
        flicker: 0.15,
      ),
      AvatarScene.campfire => LightRig(
        keyColor: AppPalette.campfireKey.toARGB32(),
        keyIntensity: 1.0,
        keyX: -0.49,
        keyY: -0.872,
        rimColor: AppPalette.campfireRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.campfireAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.campfireFog.toARGB32(),
        flicker: 1.0,
      ),
      AvatarScene.beach => LightRig(
        keyColor: AppPalette.beachKey.toARGB32(),
        keyIntensity: 0.9,
        keyX: 0.939,
        keyY: 0.343,
        rimColor: AppPalette.beachRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.beachAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.beachFog.toARGB32(),
        flicker: 0.0,
      ),
      AvatarScene.deepSpace => LightRig(
        keyColor: AppPalette.deepSpaceKey.toARGB32(),
        keyIntensity: 0.7,
        keyX: 0.622,
        keyY: 0.783,
        rimColor: AppPalette.deepSpaceRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.deepSpaceAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.deepSpaceFog.toARGB32(),
        flicker: 0.0,
      ),
      AvatarScene.cafe => LightRig(
        keyColor: AppPalette.cafeKey.toARGB32(),
        keyIntensity: 0.85,
        keyX: -0.323,
        keyY: 0.946,
        rimColor: AppPalette.cafeRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.cafeAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.cafeFog.toARGB32(),
        flicker: 0.0,
      ),
      AvatarScene.rooftop => LightRig(
        keyColor: AppPalette.rooftopKey.toARGB32(),
        keyIntensity: 0.7,
        keyX: -0.582,
        keyY: 0.813,
        rimColor: AppPalette.rooftopRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.rooftopAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.rooftopFog.toARGB32(),
        flicker: 0.0,
      ),
      AvatarScene.mountainHut => LightRig(
        keyColor: AppPalette.mountainHutKey.toARGB32(),
        keyIntensity: 0.95,
        keyX: 0.921,
        keyY: -0.389,
        rimColor: AppPalette.mountainHutRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.mountainHutAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.mountainHutFog.toARGB32(),
        flicker: 0.6,
      ),
      AvatarScene.forestCabin => LightRig(
        keyColor: AppPalette.forestCabinKey.toARGB32(),
        keyIntensity: 0.9,
        keyX: 0.955,
        keyY: 0.296,
        rimColor: AppPalette.forestCabinRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.forestCabinAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.forestCabinFog.toARGB32(),
        flicker: 0.2,
      ),
      AvatarScene.trainCompartment => LightRig(
        keyColor: AppPalette.trainCompartmentKey.toARGB32(),
        keyIntensity: 0.85,
        keyX: -0.589,
        keyY: 0.808,
        rimColor: AppPalette.trainCompartmentRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.trainCompartmentAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.trainCompartmentFog.toARGB32(),
        flicker: 0.05,
      ),
      AvatarScene.library => LightRig(
        keyColor: AppPalette.libraryKey.toARGB32(),
        keyIntensity: 0.8,
        keyX: -0.921,
        keyY: -0.389,
        rimColor: AppPalette.libraryRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.libraryAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.libraryFog.toARGB32(),
        flicker: 0.1,
      ),
      AvatarScene.workshop => LightRig(
        keyColor: AppPalette.workshopKey.toARGB32(),
        keyIntensity: 0.85,
        keyX: 0.866,
        keyY: 0.5,
        rimColor: AppPalette.workshopRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.workshopAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.workshopFog.toARGB32(),
        flicker: 0.0,
      ),
      AvatarScene.greenhouse => LightRig(
        keyColor: AppPalette.greenhouseKey.toARGB32(),
        keyIntensity: 0.8,
        keyX: 0.643,
        keyY: 0.766,
        rimColor: AppPalette.greenhouseRim.toARGB32(),
        rimIntensity: _rimIntensity,
        ambientColor: AppPalette.greenhouseAmbient.toARGB32(),
        ambientAmount: _ambientAmount,
        fogColor: AppPalette.greenhouseFog.toARGB32(),
        flicker: 0.05,
      ),
    };
  }
}
