/// The Rive scenes replacing photo backgrounds. Names mirror
/// `rive/CONTRACT.md` (`assets/rive/scenes/<sceneId>.riv`).
enum AvatarScene {
  livingRoom,
  campfire,
  beach,
  deepSpace,
  cafe,
  rooftop,
  mountainHut,
  forestCabin,
  trainCompartment,
  library,
  workshop,
  greenhouse;

  /// The scene used when nothing else is set (new chats, unmappable values).
  static const AvatarScene defaultScene = AvatarScene.campfire;

  /// The scenes the stage has a drawing for, in the order they are offered to
  /// the user and the LLM.
  static const List<AvatarScene> drawn = <AvatarScene>[
    AvatarScene.campfire,
    AvatarScene.mountainHut,
    AvatarScene.rooftop,
    AvatarScene.livingRoom,
    AvatarScene.trainCompartment,
    AvatarScene.library,
    AvatarScene.cafe,
    AvatarScene.beach,
    AvatarScene.forestCabin,
    AvatarScene.deepSpace,
    AvatarScene.workshop,
    AvatarScene.greenhouse,
  ];

  /// What the stage shows for this scene: itself when drawn, else the
  /// campfire. Stored data is never rewritten.
  AvatarScene get onStage => drawn.contains(this) ? this : AvatarScene.campfire;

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
    AvatarScene.workshop => const <SceneEvent>[
      SceneEvent.plane,
      SceneEvent.seagulls,
    ],
    AvatarScene.greenhouse => const <SceneEvent>[
      SceneEvent.lightsOff,
      SceneEvent.lightsOn,
    ],
    AvatarScene.rooftop ||
    AvatarScene.mountainHut ||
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
    AvatarScene.rooftop ||
    AvatarScene.mountainHut ||
    AvatarScene.forestCabin ||
    AvatarScene.trainCompartment ||
    AvatarScene.library => true,
    AvatarScene.workshop || AvatarScene.greenhouse => false,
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
    AvatarScene.rooftop => const <SceneEvent>[
      SceneEvent.fireworks,
      SceneEvent.plane,
      SceneEvent.shootingStar,
      SceneEvent.windowsLit,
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
    AvatarScene.workshop || AvatarScene.greenhouse => drawnEvents,
  };
}

/// Every scene's `eventId` values, in contract order. `rain` is shared by
/// campfire, beach, cafe, forest cabin, train and library, `shootingStar` by
/// campfire and rooftop, `flare` by campfire and mountainHut; per-scene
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
  fireworks,
  plane,
  windowsLit,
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
  // City by night → rooftop
  'cityscrape': AvatarScene.rooftop,
  'balconyViewOfCityByNight': AvatarScene.rooftop,
  'rooftop': AvatarScene.rooftop,
  // Snow → mountainHut
  'snowyMountain': AvatarScene.mountainHut,
  'mountainHut': AvatarScene.mountainHut,
  // The nearest of the newer scenes
  'forest': AvatarScene.forestCabin,
  'forestCabin': AvatarScene.forestCabin,
  'trainCompartment': AvatarScene.trainCompartment,
  'library': AvatarScene.library,
  'workshop': AvatarScene.workshop,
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
AvatarScene? maybeSceneFromStoredBackground(String? name) =>
    _legacyBackgroundToScene[name];
