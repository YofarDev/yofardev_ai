/// The Rive scenes replacing photo backgrounds. Names mirror
/// `rive/CONTRACT.md` (`assets/rive/scenes/<sceneId>.riv`).
enum AvatarScene {
  livingRoom,
  campfire,
  beach,
  deepSpace,
  cafe,
  mountainHut,
  forestCabin,
  trainCompartment,
  library,
  greenhouse;

  /// The scene used when nothing else is set (new chats, unmappable values).
  static const AvatarScene defaultScene = AvatarScene.campfire;

  /// The scenes the stage has a drawing for, in the order they are offered to
  /// the user and the LLM.
  static const List<AvatarScene> drawn = <AvatarScene>[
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
  ];

  /// What the stage shows for this scene: itself when drawn, else the
  /// campfire. Stored data is never rewritten.
  AvatarScene get onStage => drawn.contains(this) ? this : AvatarScene.campfire;

  /// What the place is, for the LLM, with the words a user would say in French
  /// and in English: the name alone does not tell it that the "refuge" is
  /// [mountainHut].
  String get llmHint => switch (this) {
    AvatarScene.campfire => 'feu de camp, bivouac, campfire at night',
    AvatarScene.mountainHut =>
      'refuge, chalet de montagne sous la neige, snowy mountain hut',
    AvatarScene.livingRoom => 'salon, maison, living room, home',
    AvatarScene.trainCompartment => 'train, compartiment, train compartment',
    AvatarScene.library => 'bibliothèque, library',
    AvatarScene.cafe => 'café, coffee shop',
    AvatarScene.beach => 'plage, mer, beach, seaside',
    AvatarScene.forestCabin => 'cabane en forêt, bois, cabin in the woods',
    AvatarScene.deepSpace => 'espace, vaisseau, deep space, spaceship',
    AvatarScene.greenhouse => 'serre, plantes, greenhouse',
  };

  /// The [drawn] scenes as the LLM reads them: `beach (plage, …)`.
  static String get llmList => drawn
      .map((AvatarScene scene) => '${scene.name} (${scene.llmHint})')
      .join(', ');

  /// The scene events the drawn stage can play (none in the train: its tunnel
  /// comes by itself).
  List<SceneEvent> get drawnEvents => switch (this) {
    AvatarScene.campfire => const <SceneEvent>[
      SceneEvent.flare,
      SceneEvent.owlHoot,
    ],
    AvatarScene.livingRoom => const <SceneEvent>[
      SceneEvent.lightsOff,
      SceneEvent.lightsOn,
    ],
    AvatarScene.library => const <SceneEvent>[
      SceneEvent.lightning,
      SceneEvent.clockChime,
      SceneEvent.lightsOff,
      SceneEvent.lightsOn,
    ],
    AvatarScene.cafe => const <SceneEvent>[SceneEvent.espresso],
    AvatarScene.beach => const <SceneEvent>[
      SceneEvent.bigWave,
      SceneEvent.seagulls,
    ],
    AvatarScene.forestCabin => const <SceneEvent>[
      SceneEvent.gust,
      SceneEvent.lanternFlicker,
    ],
    AvatarScene.deepSpace => const <SceneEvent>[
      SceneEvent.meteor,
      SceneEvent.warp,
      SceneEvent.alienShip,
      SceneEvent.lightsOff,
      SceneEvent.lightsOn,
    ],
    AvatarScene.greenhouse => const <SceneEvent>[
      SceneEvent.lightsOff,
      SceneEvent.lightsOn,
    ],
    AvatarScene.mountainHut => const <SceneEvent>[
      SceneEvent.flare,
      SceneEvent.gust,
    ],
    AvatarScene.trainCompartment => const <SceneEvent>[],
  };

  /// Whether the scene is a diorama with depth planes, so its file reads the
  /// parallax numbers (and the sensors are worth running). The scenes that only
  /// exist on the drawn stage are not.
  bool get isDiorama => switch (this) {
    AvatarScene.livingRoom ||
    AvatarScene.campfire ||
    AvatarScene.beach ||
    AvatarScene.deepSpace ||
    AvatarScene.cafe ||
    AvatarScene.mountainHut ||
    AvatarScene.forestCabin ||
    AvatarScene.trainCompartment ||
    AvatarScene.library => true,
    AvatarScene.greenhouse => false,
  };

  /// The scene events this scene's `.riv` state machine can play.
  List<SceneEvent> get allowedEvents => switch (this) {
    AvatarScene.livingRoom => const <SceneEvent>[
      SceneEvent.lightsOff,
      SceneEvent.lightsOn,
      SceneEvent.tvOn,
      SceneEvent.catWalksBy,
    ],
    AvatarScene.campfire => const <SceneEvent>[
      SceneEvent.flare,
      SceneEvent.rain,
      SceneEvent.shootingStar,
      SceneEvent.owlHoot,
    ],
    AvatarScene.beach => const <SceneEvent>[
      SceneEvent.bigWave,
      SceneEvent.seagulls,
      SceneEvent.sunset,
      SceneEvent.rain,
    ],
    AvatarScene.deepSpace => const <SceneEvent>[
      SceneEvent.meteor,
      SceneEvent.warp,
      SceneEvent.alienShip,
      SceneEvent.nebulaPulse,
    ],
    AvatarScene.cafe => const <SceneEvent>[
      SceneEvent.espresso,
      SceneEvent.doorbell,
      SceneEvent.rain,
      SceneEvent.neonFlicker,
    ],
    AvatarScene.mountainHut => const <SceneEvent>[
      SceneEvent.snowfall,
      SceneEvent.flare,
      SceneEvent.aurora,
      SceneEvent.bell,
    ],
    AvatarScene.forestCabin => const <SceneEvent>[
      SceneEvent.gust,
      SceneEvent.fireflies,
      SceneEvent.rain,
      SceneEvent.lanternFlicker,
    ],
    AvatarScene.trainCompartment => const <SceneEvent>[
      SceneEvent.tunnel,
      SceneEvent.whistle,
      SceneEvent.station,
      SceneEvent.rain,
    ],
    AvatarScene.library => const <SceneEvent>[
      SceneEvent.lightning,
      SceneEvent.bookFlutter,
      SceneEvent.clockChime,
      SceneEvent.rain,
    ],
    // drawn stage only
    AvatarScene.greenhouse => drawnEvents,
  };
}

/// Every scene's `eventId` values, in contract order. `rain` is shared by
/// campfire, beach, cafe, forest cabin, train and library, `flare` by campfire and mountainHut; per-scene
/// validity is decided by [AvatarScene.allowedEvents].
enum SceneEvent {
  lightsOff,
  lightsOn,
  tvOn,
  catWalksBy,
  flare,
  rain,
  shootingStar,
  owlHoot,
  bigWave,
  seagulls,
  sunset,
  meteor,
  warp,
  alienShip,
  nebulaPulse,
  espresso,
  doorbell,
  neonFlicker,
  snowfall,
  aurora,
  bell,
  gust,
  fireflies,
  lanternFlicker,
  tunnel,
  whistle,
  station,
  lightning,
  bookFlutter,
  clockChime,
}

/// v3 photo-background names mapped to the nearest scene. Used when stored
/// data or replies mention a legacy background; stored data is never
/// rewritten.
const Map<String, AvatarScene> _legacyBackgroundToScene = <String, AvatarScene>{
  // Indoors → livingRoom
  'bedroom': AvatarScene.livingRoom,
  'classroom': AvatarScene.livingRoom,
  'office': AvatarScene.livingRoom,
  'mall': AvatarScene.livingRoom,
  'hallMansion': AvatarScene.livingRoom,
  'artGallery': AvatarScene.livingRoom,
  'cinema': AvatarScene.livingRoom,
  'livingRoom': AvatarScene.livingRoom,
  'christmasLivingRoom': AvatarScene.livingRoom,
  // Nature → campfire
  'lake': AvatarScene.campfire,
  'park': AvatarScene.campfire,
  'sakuraTrees': AvatarScene.campfire,
  'japaneseGarden': AvatarScene.campfire,
  'campfire': AvatarScene.campfire,
  // Water → beach
  'beach': AvatarScene.beach,
  'tropicalIsland': AvatarScene.beach,
  'swimmingPool': AvatarScene.beach,
  // Cafés and restaurants → cafe
  'restaurant': AvatarScene.cafe,
  'parisianCafe': AvatarScene.cafe,
  'cafe': AvatarScene.cafe,
  // City by night, and the rooftop the app once had → livingRoom, whose window
  // looks over the roofs
  'cityscrape': AvatarScene.livingRoom,
  'balconyViewOfCityByNight': AvatarScene.livingRoom,
  'rooftop': AvatarScene.livingRoom,
  // Snow → mountainHut
  'snowyMountain': AvatarScene.mountainHut,
  'mountainHut': AvatarScene.mountainHut,
  // The nearest of the newer scenes
  'forest': AvatarScene.forestCabin,
  'forestCabin': AvatarScene.forestCabin,
  'trainCompartment': AvatarScene.trainCompartment,
  'library': AvatarScene.library,
  // The seaplane workshop the app once had, by the sea
  'workshop': AvatarScene.beach,
  'greenhouse': AvatarScene.greenhouse,
  // Space and the rest of the urban set → deepSpace
  'deepSpace': AvatarScene.deepSpace,
  'street': AvatarScene.deepSpace,
  'facadeMansion': AvatarScene.deepSpace,
};

/// Maps any stored background name to a scene; anything unknown (or absent)
/// falls back to the default scene. Use for `Chat.avatar`, where a
/// background value always exists.
AvatarScene sceneFromStoredBackground(String? name) =>
    _legacyBackgroundToScene[name] ?? AvatarScene.defaultScene;

/// Maps a stored background name to a scene, or null when the value is not
/// recognized. Use for optional config fields, where null means "no change".
/// A reply may copy the hint of [AvatarScene.llmList] along with the name.
AvatarScene? maybeSceneFromStoredBackground(String? name) =>
    _legacyBackgroundToScene[name?.split('(').first.trim()];
