import 'dart:math' as math;

/// The places drawn in `assets/rive/stage.riv`.
enum StagePlace {
  campfire,
  mountainHut,
  livingRoom,
  trainCompartment,
  library,
  cafe,
  beach,
  forestCabin,
  deepSpace,
  greenhouse,
}

/// What the user can touch in a place, or an event can set off there ([storm]:
/// a flash of lightning, [warp]: the ship rushes on, [lamp] in
/// the forest). [gust]: snow thrown against the hut's window.
enum StageTouch {
  fire,
  owl,
  lamp,
  cat,
  curtain,
  clock,
  storm,
  espresso,
  window,
  seagull,
  wave,
  squirrel,
  branch,
  planet,
  sun,
  shuttle,
  warp,
  plant,
  water,
  kettle,
  gust,
}

/// What a life did in this frame, for the other lives to react to.
enum StageLifeEvent {
  fireCrack,
  owlHoot,
  owlTurn,
  lightning,
  bigWave,

  /// The squirrel turns towards the avatar, hides, or comes back.
  squirrelTurns,
  squirrelFlees,
  squirrelReturns,

  /// Birds come across the forest.
  birds,
}

/// A sound to play now.
enum StageSound {
  owl,
  embers0,
  embers1,
  lamp,
  purr,
  curtain,
  cloth,
  servo,
  thunder,
  chime,
  steam,
  wipe,
  gull,
  flap,
  leaves,
  scurry,
  click,
  radio,
  drip,
  gust;

  /// The kind the app plays: the embers are one sound with two strengths.
  String get kind => switch (this) {
    embers0 || embers1 => 'embers',
    click => 'switch',
    _ => name,
  };
}

/// What a staring contest asks of the beach's gull.
enum GullCue {
  none,

  /// It stares back, still.
  held,

  /// It gives up, and flies off.
  yields,

  /// It has won, and says so.
  wins,
}

/// What the avatar asks of the leaf it plays with.
enum LeafCue {
  none,

  /// It falls past the avatar's face.
  falls,

  /// The avatar blows it back up.
  puffed,
}

/// Seconds a leaf it plays with takes to reach the avatar's face.
const double leafAtFace = 5.2;

/// One frame of the stage: the inputs, the signals the lives share, and the
/// values to write to the Rive view model. Pure Dart.
class StageLifeFrame {
  /// Seconds since the start, and since the last frame.
  double t = 0;
  double dt = 0;

  // ---- inputs
  /// The place the avatar is in or on its way to.
  StagePlace place = StagePlace.campfire;

  /// Where the user makes the avatar look, -1..1 (0, 0: nobody touches).
  double fingerX = 0;
  double fingerY = 0;

  /// What was just touched (emptied after each frame).
  final Set<StageTouch> touches = <StageTouch>{};

  /// Where a finger rubs the place, in its own px (emptied after each frame).
  final List<(double, double)> rubs = <(double, double)>[];

  /// Where the avatar looks when the lamp of the place is touched, -1..1
  /// (x to the right, y down).
  (double, double) lampLook = (-.75, .05);

  // ---- shared signals
  /// The strength of the wind, 0..1.
  double wind = 0.3;

  /// The brightness of the fire, around 1 (0.7: a dip, 1.5: a flare).
  double glow = 1;

  /// Seconds from the last flash of lightning to its thunder.
  double thunderWait = 0;

  /// The avatar greets the cat, which stays awake to see it.
  bool catWatched = false;

  /// The cat answers the greeting (until it has).
  bool catAnswers = false;

  /// The sea's breath: how far up the sand its wave is, around 0..1 (a big one
  /// goes further).
  double tide = 0;

  /// What the staring contest asks of the gull.
  GullCue gull = GullCue.none;

  /// What the avatar asks of the leaf it plays with, and where that leaf is, in
  /// place px (null: there is none).
  LeafCue leafCue = LeafCue.none;
  (double, double)? leaf;

  /// This frame only.
  final Set<StageLifeEvent> events = <StageLifeEvent>{};

  // ---- outputs, keyed by view model property
  final Map<String, double> numbers = <String, double>{};

  /// 0xFFRRGGBB.
  final Map<String, int> colors = <String, int>{};
  final List<String> triggers = <String>[];
  final List<StageSound> sounds = <StageSound>[];

  /// The `wave` boolean of the view model.
  bool wave = false;

  void begin(double step) {
    dt = step;
    t += step;
    events.clear();
    triggers.clear();
    sounds.clear();
    wind = windAt(t);
    numbers['vent'] = wind;
  }

  void end() {
    touches.clear();
    rubs.clear();
  }

  /// A calm wind, with a soft gust every 9 to 14 s.
  static double windAt(double t) {
    final double base =
        0.26 + 0.10 * math.sin(t * 0.53) + 0.07 * math.sin(t * 1.31 + 1.7);
    double gust = 0;
    for (final (double period, double start, double length, double strength)
        in const <(double, double, double, double)>[
          (23, 4, 3.6, 0.55),
          (23, 15.5, 2.8, 0.38),
        ]) {
      final double u = ((t - start) % period) / length;
      if (u < 1) {
        gust += strength * math.pow(math.sin(math.pi * math.pow(u, 0.7)), 2);
      }
    }
    return (base + gust).clamp(0, 1).toDouble();
  }
}

/// A part of the stage that lives on its own.
abstract interface class StageLifePart {
  void advance(StageLifeFrame frame);
}

/// Moves [from] towards [to] at [speed] per second, whatever the frame rate.
double glide(double from, double to, double speed, double dt) =>
    from + (to - from) * (1 - math.exp(-dt * speed));

/// Mixes two 0xFFRRGGBB colours.
int mixColor(int a, int b, double k) {
  final double q = k.clamp(0, 1).toDouble();
  int channel(int shift) {
    final int from = (a >> shift) & 255;
    final int to = (b >> shift) & 255;
    return (from + (to - from) * q).round() << shift;
  }

  return 0xFF000000 | channel(16) | channel(8) | channel(0);
}
