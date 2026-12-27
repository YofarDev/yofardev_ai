import 'stage_life_frame.dart';

/// What the eyes do during a [PlaceLook].
enum LookEyes {
  /// They rest on it, with the head.
  still,

  /// On the user: small jumps from one eye to the other.
  viewer,

  /// Down a book's title in three steps, a rest, then the next book.
  titles,

  /// They follow the clock's pendulum.
  pendulum,

  /// Small jumps around it, after a moth.
  moth,

  /// Out of the train: they go with the landscape, then jump back.
  landscape,

  /// Shut, while the train rocks the head.
  rocking,

  /// They come down with a snowflake, then pick another.
  snow,
}

/// One thing the avatar looks at in a place when nobody speaks to it.
class PlaceLook {
  const PlaceLook({
    required this.x,
    required this.y,
    required this.share,
    required this.min,
    required this.max,
    this.head = 0,
    this.roll = 0,
    this.eyes = LookEyes.still,
    this.eyesX = 0,
    this.eyesY = 0,
    this.lid = 0,
  });

  /// Where it is: x to the right, y down, -1..1.
  final double x, y;

  /// How much of the way the head goes, 0..1.
  final double head;

  /// How far the head leans to the side.
  final double roll;

  /// How much of the time it takes, 0..1.
  final double share;

  /// The shortest and the longest look, in seconds.
  final double min, max;

  /// What the eyes do and, for those that move along something, where they
  /// start from (the values written to the file).
  final LookEyes eyes;
  final double eyesX, eyesY;

  /// How low the eyelids are, 0 (open) to 1 (closed).
  final double lid;

  /// How often it comes, next to the others of its place.
  double get weight => share / ((min + max) / 2);
}

/// The squirrel on its branch.
const PlaceLook squirrelLook = PlaceLook(
  x: .40,
  y: -.65,
  head: .40,
  share: .25,
  min: 4,
  max: 8,
);

/// The places with their own idle life: few, long looks at what is there, no
/// gesture without a cause and rare sighs. The campfire has none here: its idle
/// life is `AvatarLife`'s own. Chosen on two unlabelled
/// films.
const Map<StagePlace, List<PlaceLook>>
placeLooks = <StagePlace, List<PlaceLook>>{
  StagePlace.library: <PlaceLook>[
    // the shelves on the right
    PlaceLook(
      x: .60,
      y: -.35,
      head: .45,
      roll: .22,
      share: .35,
      min: 6,
      max: 12,
      eyes: LookEyes.titles,
      eyesX: .75,
      eyesY: -.55,
    ),
    // the shelves on the left, lower
    PlaceLook(
      x: -.50,
      y: .20,
      head: .45,
      roll: -.18,
      share: .15,
      min: 5,
      max: 9,
      eyes: LookEyes.titles,
      eyesX: -.70,
      eyesY: .16,
    ),
    // the clock
    PlaceLook(
      x: -.20,
      y: 0,
      head: 1,
      share: .20,
      min: 6,
      max: 14,
      eyes: LookEyes.pendulum,
      eyesX: -.65,
      eyesY: -.20,
    ),
    // the lamp
    PlaceLook(x: .73, y: 0, head: .45, share: .10, min: 3, max: 5),
    PlaceLook(x: 0, y: 0, share: .20, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.beach: <PlaceLook>[
    // the horizon, on either side
    PlaceLook(x: .55, y: -.08, head: .5, share: .175, min: 6, max: 11),
    PlaceLook(x: -.55, y: -.08, head: .5, share: .175, min: 6, max: 11),
    // the sun on its face, eyes shut
    PlaceLook(x: 0, y: -.35, head: .75, share: .20, min: 6, max: 9, lid: 1),
    // the gull on its post
    PlaceLook(x: .66, y: .2, head: .5, share: .15, min: 3, max: 6),
    // the clouds and the birds far away
    PlaceLook(x: -.5, y: -.5, head: .45, share: .10, min: 3, max: 6),
    PlaceLook(x: 0, y: 0, share: .20, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.forestCabin: <PlaceLook>[
    squirrelLook,
    // the leaves on the left
    PlaceLook(x: -.30, y: -.65, head: .40, share: .15, min: 3, max: 6),
    // the grass by the cabin
    PlaceLook(x: -.55, y: .30, head: .45, share: .15, min: 4, max: 8),
    // an ear to the forest, eyes shut
    PlaceLook(x: 0, y: 0, roll: .12, share: .25, min: 6, max: 12, lid: 1),
    PlaceLook(x: 0, y: 0, share: .20, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.livingRoom: <PlaceLook>[
    // the cat
    PlaceLook(x: .66, y: .12, head: .55, share: .30, min: 4, max: 9),
    // the moth around the lamp
    PlaceLook(
      x: -.72,
      y: -.12,
      head: .42,
      share: .15,
      min: 3,
      max: 6,
      eyes: LookEyes.moth,
    ),
    // the window behind, over the shoulder
    PlaceLook(x: -.35, y: -.45, head: .45, share: .15, min: 4, max: 8),
    // nothing: lost in thought
    PlaceLook(x: .05, y: .40, head: .35, share: .15, min: 6, max: 12, lid: .3),
    PlaceLook(x: 0, y: 0, share: .25, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.cafe: <PlaceLook>[
    // the street, on either side of its head
    PlaceLook(x: -.42, y: -.45, head: .45, share: .14, min: 4, max: 9),
    PlaceLook(x: .38, y: -.45, head: .45, share: .14, min: 4, max: 9),
    // the counter, lost in thought
    PlaceLook(x: .45, y: .40, head: .38, share: .17, min: 5, max: 10, lid: .3),
    // the cat asleep on the display case
    PlaceLook(x: -.74, y: -.34, head: .45, share: .15, min: 4, max: 7),
    // the coffee machine
    PlaceLook(x: .70, y: -.03, head: .42, share: .10, min: 3, max: 5),
    PlaceLook(x: 0, y: 0, share: .30, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.trainCompartment: <PlaceLook>[
    // the landscape: the head keeps quiet, the eyes go with it
    PlaceLook(
      x: .50,
      y: -.18,
      head: .5,
      share: .35,
      min: 6,
      max: 14,
      eyes: LookEyes.landscape,
      eyesX: .75,
      eyesY: -.22,
    ),
    PlaceLook(
      x: -.50,
      y: -.18,
      head: .5,
      share: .15,
      min: 5,
      max: 9,
      eyes: LookEyes.landscape,
      eyesX: -.35,
      eyesY: -.22,
    ),
    // the birds that keep up with the train
    PlaceLook(x: .22, y: -.62, head: .40, share: .10, min: 3, max: 6),
    // rocked, eyes shut
    PlaceLook(
      x: 0,
      y: .10,
      head: .6,
      share: .20,
      min: 6,
      max: 12,
      eyes: LookEyes.rocking,
      lid: 1,
    ),
    PlaceLook(x: 0, y: 0, share: .20, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.mountainHut: <PlaceLook>[
    // the fire
    PlaceLook(x: .65, y: .30, head: .42, share: .35, min: 8, max: 16, lid: .15),
    // the snow at the window
    PlaceLook(
      x: -.55,
      y: -.42,
      head: .45,
      share: .25,
      min: 6,
      max: 12,
      eyes: LookEyes.snow,
      eyesX: -.65,
      eyesY: -.70,
    ),
    // the warmth on its face, eyes shut
    PlaceLook(x: .35, y: .05, head: .6, share: .15, min: 5, max: 9, lid: 1),
    // the kettle
    PlaceLook(x: .67, y: .03, head: .42, share: .05, min: 3, max: 5),
    PlaceLook(x: 0, y: 0, share: .20, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.deepSpace: <PlaceLook>[
    // the planet, on either side of its head
    PlaceLook(x: -.45, y: -.45, head: .45, share: .20, min: 6, max: 12),
    PlaceLook(x: .45, y: -.45, head: .45, share: .20, min: 6, max: 12),
    // standing by
    PlaceLook(
      x: .30,
      y: -.05,
      head: .55,
      share: .15,
      min: 6,
      max: 12,
      lid: .15,
    ),
    // its fern
    PlaceLook(x: -.62, y: .16, head: .45, share: .15, min: 4, max: 7),
    // the chain of the lamps
    PlaceLook(x: -.62, y: -.60, head: .40, share: .05, min: 2, max: 4),
    PlaceLook(x: 0, y: 0, share: .25, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
  StagePlace.greenhouse: <PlaceLook>[
    // the big leaf, very closely
    PlaceLook(
      x: -.65,
      y: -.05,
      head: .5,
      roll: -.12,
      share: .30,
      min: 5,
      max: 10,
      eyes: LookEyes.titles,
      eyesX: -.70,
      eyesY: -.30,
    ),
    // the warm mist, eyes shut
    PlaceLook(x: 0, y: -.25, head: .8, share: .20, min: 5, max: 10, lid: 1),
    // the basin
    PlaceLook(x: .69, y: .30, head: .45, share: .15, min: 4, max: 8),
    // the moth at the bulb
    PlaceLook(
      x: .57,
      y: -.55,
      head: .40,
      share: .15,
      min: 3,
      max: 5,
      eyes: LookEyes.moth,
    ),
    PlaceLook(x: 0, y: 0, share: .20, min: 4, max: 8, eyes: LookEyes.viewer),
  ],
};
