import 'dart:math' as math;

import 'cafe_reactions.dart';
import 'cat_greeting.dart';
import 'face_pose.dart';
import 'forest_reactions.dart';
import 'greenhouse_reactions.dart';
import 'hut_reactions.dart';
import 'place_looks.dart';
import 'place_reactions.dart';
import 'ship_reactions.dart';
import 'stage_life_frame.dart';
import 'staring_contest.dart';
import 'storm_reaction.dart';
import 'train_reactions.dart';
import 'wave_reaction.dart';

// ---- settings
// Breathing: duration and depth of a cycle, then the sigh.
const double _cycleMin = 3.5, _cycleMax = 5.2;
const double _depthMin = .75, _depthMax = 1.15;
const double _sighDepth = 1.8, _sighDuration = 6, _sighMin = 30, _sighMax = 70;
// Blinks.
const double _blinkMin = 2, _blinkMax = 6, _blinkSpacing = 2.0;
const double _blinkDouble = .14, _blinkOnShift = .6;
// Share of closing: 0 open, 1 closed.
const double _heavyLid = .2, _squint = .3;
// Head: stiffness of the spring (90 % of the way in 3.9 / stiffness seconds).
const double _restStiffness = 4.6, _touchStiffness = 9, _fingerStiffness = 15;
// Seconds between the eyes leaving and the head leaving.
const double _eyeLead = .1;
const double _tiltChance = .28;
// How much the head leans when it turns.
const double _turnLean = .12;
// Reactions.
const double _crackChance = .35, _crackRest = 8;
const double _gestureMin = 20, _gestureMax = 45, _yawnRest = 100;
// A place with its own looks: how many of them are drawn at a time, the sighs,
// and the way down a title (three steps, a rest, the next book).
const int _bagSize = 40;
const double _calmSighDepth = 1.4, _calmSighMin = 180, _calmSighMax = 360;
const int _titleSteps = 3;
const double _titleStep = .45, _titleDrop = .15, _bookGap = .12;
const double _titleRestMin = .9, _titleRestMax = 1.8;
// How far the eyes go with the pendulum, for a full swing.
const double _pendulumEyes = .21;
// The first slow blink at the cat, the others, and how often it answers.
const double _greetFirstMin = 45, _greetFirstMax = 90;
const double _greetMin = 130, _greetMax = 230, _catAnswerChance = .75;
// The first staring contest with the gull, the others, and how often it wins.
const double _stareFirstMin = 45, _stareFirstMax = 90;
const double _stareMin = 140, _stareMax = 240, _stareWins = .67;
// A big wave: how often it turns its head, and the rest after.
const double _waveChance = .7, _waveRest = 40;
// Following the gull's flight: where its px are, how soon, how far.
const double _flightX = 416, _flightWide = 370, _flightY = 660;
const double _flightHigh = 560, _flightWait = .2, _flightEnd = -1;
// How fast the eyes shut in the sun, and the breath a wave is worth.
const double _drowsySpeed = 5, _seaBreath = 1.2;
// How far the eyes jump after the moth, and how long they rest.
const double _mothX = .14, _mothY = .2, _mothMin = .45, _mothMax = 1.3;
// The landscape: how long the eyes go with it, how far, how uneven.
const double _rideLength = 1.1, _rideFar = .4, _rideVaries = .2;
// The train rocks the head: how far, and how long a swing takes.
const double _rockFar = .09, _rockLength = 1.6;
// A snowflake: how long and how far down it is followed, and how far apart two
// of them fall.
const double _flakeMin = 2.6,
    _flakeMax = 4.2,
    _flakeDown = .5,
    _flakeWide = .22;
// On watch in the ship: a crisper head.
const double _watchStiffness = 6.5;
// How fast the eyes shut at a clap of thunder.
const double _startleSpeed = 26;
// Wind: nothing moves below the threshold.
const double _windThreshold = .45;
const int _strandCount = 5, _cordCount = 2;

/// A spot the idle avatar looks at: x to the right, y down, then the spread.
enum _Spot {
  viewer(0, 0, .03, .02),
  fire(.34, .22, .02, .05),
  sky(0, -.30, .24, .04),
  ground(0, .30, .18, .04),
  tent(-.32, .06, .03, .06),
  owl(.34, -.30, .01, .02);

  const _Spot(this.x, this.y, this.dx, this.dy);
  final double x, y, dx, dy;
}

enum _Mimic {
  none(0),
  brows(.7),
  surprised(1.1),
  pout(1.2),
  exhale(3.4),
  yawn(2.5);

  const _Mimic(this.duration);
  final double duration;
}

class _Spring {
  double x = 0, v = 0;

  void towards(double target, double stiffness, double damping, double dt) {
    final int n = math.max(1, (dt * 120).ceil());
    final double h = dt / n;
    for (int i = 0; i < n; i++) {
      v +=
          (stiffness * stiffness * (target - x) - 2 * damping * stiffness * v) *
          h;
      x += v * h;
    }
  }
}

/// The avatar when it does not speak: breathing, look, head, blinks, small
/// gestures, wind.
class AvatarLife implements StageLifePart {
  AvatarLife([int? seed]) : _random = math.Random(seed) {
    _hold = _between(2, 4);
    _nextBlink = _between(1, 3);
    _nextSigh = _between(12, _sighMax);
    _nextMimic = _between(_gestureMin, _gestureMax);
    _nextHeaviness = _between(20, 60);
    _newCycle();
  }

  final math.Random _random;

  /// A mood shows on the face: no yawn, pout or raised brows over it.
  bool moody = false;

  /// The avatar speaks, or something holds its head: a storm does not interrupt.
  bool busy = false;

  /// Reduced motion: the place keeps still, and nothing makes the avatar start.
  bool calm = false;

  /// The avatar looks at a finger or at what was just touched.
  bool get follows => _priority;

  // ---- look
  _Spot _spot = _Spot.viewer;
  double _cx = 0, _cy = 0; // where the eyes go
  double _tx = 0, _ty = 0, _lead = 0; // where the head goes, a moment later
  double _share = .78, _hold = 3, _tilt = 0;
  double _stiffness = _restStiffness, _touch = 0, _touchX = 0, _touchY = 0;
  bool _priority = false;
  final _Spring _headX = _Spring(), _headY = _Spring(), _roll = _Spring();
  double _eyesX = 0, _eyesY = 0, _saccadeX = 0, _saccadeY = 0;
  double _nextSaccade = 1;

  // ---- the place's own looks (null: the campfire's)
  StagePlace? _here;
  List<PlaceLook>? _looks;
  PlaceLook? _now;
  final List<PlaceLook> _bag = <PlaceLook>[];
  double _mothIn = 0, _mothAtX = 0, _mothAtY = 0;
  double _browTilt = 0, _bend = 0;
  double _rideAge = 0, _rideFor = 1, _rideX = 0;
  double _titleAge = 0, _titleRest = 0, _titleShift = 0;

  final StormReaction _storm = StormReaction();
  final CatGreeting _greeting = CatGreeting();
  double _nextGreeting = 0;

  /// What holds the face for a moment, or null.
  FacePose? get _held =>
      _storm.pose ??
      _greeting.pose ??
      _flight ??
      _contest.pose ??
      _wave.pose ??
      _forest.pose ??
      _local?.pose;

  final StaringContest _contest = StaringContest();
  final WaveReaction _wave = WaveReaction();
  late final ForestReactions _forest = ForestReactions(_random);

  /// The other places, each with its own reactions, and the one it is in.
  late final Map<StagePlace, PlaceReactions> _locals =
      <StagePlace, PlaceReactions>{
        StagePlace.cafe: CafeReactions(_random),
        StagePlace.trainCompartment: TrainReactions(_random),
        StagePlace.mountainHut: HutReactions(_random),
        StagePlace.deepSpace: ShipReactions(_random),
        StagePlace.greenhouse: GreenhouseReactions(_random),
      };
  PlaceReactions? _local;
  double _nextContest = 0, _sinceWave = 0, _flightAge = 0;
  FacePose? _flight;

  // ---- eyelids
  double _nextBlink = 2, _blink = 9, _sinceBlink = 9, _second = -1;
  double _heavyFor = 0, _nextHeaviness = 30, _heavy = 0, _squinting = 0;
  double _closed = 0; // outside of a blink: 0 eyes open, 1 closed

  // ---- breath
  double _phase = 0, _cycle = 4, _depth = 1, _nextSigh = 40, _air = 0;
  _Mimic _mimicAtSigh = _Mimic.none;

  // ---- reactions and gestures
  double _owlWait = -1, _crackWait = -1, _sinceCrack = 9;
  double _nextMimic = 30, _sinceYawn = 40, _mimicAge = 9, _brows = 0;
  _Mimic _mimic = _Mimic.none;

  // ---- wind
  final List<_Spring> _strands = List<_Spring>.generate(
    _strandCount,
    (int _) => _Spring(),
  );
  final List<_Spring> _cords = List<_Spring>.generate(
    _cordCount,
    (int _) => _Spring(),
  );

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  @override
  void advance(StageLifeFrame frame) {
    final double dt = math.min(frame.dt, .1);
    _arrive(frame.place);
    _reactions(frame, dt);
    _look(frame, dt);
    _mimics(frame, dt);
    _lids(frame, dt);
    _breathe(frame, dt);
    _blow(frame, dt);
  }

  // ================= look and head

  void _aim(_Spot spot, double duration, {double? share}) {
    final double x = spot.x + _between(-spot.dx, spot.dx);
    final double y = spot.y + _between(-spot.dy, spot.dy);
    final double jump = math.sqrt(
      (x - _cx) * (x - _cx) + (y - _cy) * (y - _cy),
    );
    _spot = spot;
    _now = null;
    _cx = x;
    _cy = y;
    _share = share ?? _between(.65, .9);
    _lead = _eyeLead;
    _hold = duration;
    _tilt = _random.nextDouble() < _tiltChance
        ? _between(.05, .13) * (_random.nextBool() ? 1 : -1)
        : _tilt * .25;
    _blinkOnJump(jump);
  }

  /// A big change of look often comes with a blink, but not during a slow blink
  /// or when it stares.
  void _blinkOnJump(double jump) {
    if (jump > .24 &&
        !_greeting.going &&
        !_staring &&
        _sinceBlink > _blinkSpacing &&
        _random.nextDouble() < _blinkOnShift) {
      _startBlink();
    }
  }

  bool get _staring =>
      _contest.staring || _forest.staring || (_local?.staring ?? false);

  /// Another place, another way to pass the time.
  void _arrive(StagePlace place) {
    if (place == _here) return;
    final bool wasCalm = _looks != null;
    _here = place;
    _looks = placeLooks[place];
    _bag.clear();
    _storm.stop();
    _greeting.stop();
    _nextGreeting = _between(_greetFirstMin, _greetFirstMax);
    _contest.stop();
    _wave.stop();
    _flight = null;
    if (place == StagePlace.beach) {
      _nextContest = _between(_stareFirstMin, _stareFirstMax);
    }
    _forest.stop();
    if (place == StagePlace.forestCabin) _forest.arrive();
    _local?.stop();
    _local = _locals[place]?..arrive();
    _sinceWave = _waveRest;
    final bool calm = _looks != null;
    if (calm == wasCalm) return;
    if (calm) {
      _mimicAtSigh = _Mimic.none;
      _heavyFor = 0;
    }
    _nextSigh = calm
        ? _between(_calmSighMin, _calmSighMax)
        : _between(_sighMin, _sighMax);
    _aim(_Spot.viewer, _between(2, 4));
  }

  /// The next look of the place, dealt like cards: the shares hold, and the
  /// same one never comes twice in a row.
  void _nextLook(List<PlaceLook> looks) {
    if (_bag.every(_isNow)) {
      final double all = looks.fold(
        0,
        (double sum, PlaceLook look) => sum + look.weight,
      );
      for (final PlaceLook look in looks) {
        final int count = (_bagSize * look.weight / all).round();
        _bag.addAll(List<PlaceLook>.filled(math.max(1, count), look));
      }
      _bag.shuffle(_random);
    }
    final PlaceLook look = _bag.removeAt(
      _bag.indexWhere((PlaceLook look) => !_isNow(look)),
    );
    final double dx = look.x - _cx, dy = look.y - _cy;
    _now = look;
    _spot = _Spot.viewer; // none of the campfire's
    _cx = look.x;
    _cy = look.y;
    _share = look.head;
    _tilt = look.roll - look.x * look.head * _turnLean;
    _lead = _eyeLead;
    _hold = _between(look.min, look.max);
    _titleAge = 0;
    _titleShift = 0;
    _rideAge = _rideFor;
    _titleRest = _between(_titleRestMin, _titleRestMax);
    _blinkOnJump(math.sqrt(dx * dx + dy * dy));
  }

  /// Without a look of the place, the avatar looks at the user.
  bool _isNow(PlaceLook look) =>
      _now == null ? look.eyes == LookEyes.viewer : look == _now;

  /// Where the eyes go, before their limits.
  (double, double) _eyes(StageLifeFrame frame, double dt) {
    final double x = (_cx - _headX.x) + _cx;
    final double y = (_cy - _headY.x) + _cy;
    final PlaceLook? look = _now;
    switch (look?.eyes) {
      case null || LookEyes.viewer:
        return (x + _saccadeX, y + _saccadeY);
      case LookEyes.still:
        return (x, y);
      case LookEyes.titles:
        _titleAge += dt;
        if (_titleAge > _titleSteps * _titleStep + _titleRest) {
          _titleAge = 0;
          _titleRest = _between(_titleRestMin, _titleRestMax);
          _titleShift = _between(-_bookGap, _bookGap);
        }
        final int step = math.min(_titleSteps - 1, _titleAge ~/ _titleStep);
        return (look!.eyesX + _titleShift, look.eyesY + _titleDrop * step);
      case LookEyes.moth:
        _mothIn -= dt;
        if (_mothIn <= 0) {
          _mothIn = _between(_mothMin, _mothMax);
          _mothAtX = _between(-_mothX, _mothX);
          _mothAtY = _between(-_mothY, _mothY);
        }
        return (x + _mothAtX, y + _mothAtY);
      case LookEyes.rocking:
        return (x, y);
      case LookEyes.landscape:
        // Drawn curtains, or a landscape that hardly moves: nothing to follow.
        if (calm || (frame.numbers['trainRideau'] ?? 0) > 2) return (x, y);
        if (_nextRide(dt)) {
          _rideFor = _rideLength * _between(1 - _rideVaries, 1 + _rideVaries);
        }
        return (look!.eyesX - _rideFar * _rideAge / _rideFor, look.eyesY);
      case LookEyes.snow:
        if (calm) return (x, y);
        if (_nextRide(dt)) {
          _rideFor = _between(_flakeMin, _flakeMax);
          _rideX = _between(-_flakeWide, _flakeWide);
        }
        return (
          look!.eyesX + _rideX,
          look.eyesY + _flakeDown * _rideAge / _rideFor,
        );
      case LookEyes.pendulum:
        final double swing = frame.numbers['biblioBalancier'] ?? 0;
        return (look!.eyesX + _pendulumEyes * swing, look.eyesY);
    }
  }

  /// The eyes go with something: true when they jump to the next one.
  bool _nextRide(double dt) {
    _rideAge += dt;
    if (_rideAge < _rideFor) return false;
    _rideAge = 0;
    return true;
  }

  void _nextSpot() {
    if (_looks case final List<PlaceLook> looks) {
      _nextLook(looks);
      return;
    }
    if (_spot != _Spot.viewer && _random.nextDouble() < .76) {
      _aim(_Spot.viewer, _between(2.2, 5));
      return;
    }
    final double draw = _random.nextDouble();
    final _Spot spot = draw < .38
        ? _Spot.fire
        : draw < .62
        ? _Spot.sky
        : draw < .82
        ? _Spot.ground
        : _Spot.tent;
    _aim(spot == _spot ? _Spot.viewer : spot, _between(1.5, 3.4));
  }

  void _reactToStorm(StageLifeFrame frame, double dt) {
    if (_priority || busy) _storm.stop();
    if (frame.events.contains(StageLifeEvent.lightning) &&
        _here == StagePlace.library &&
        !_priority &&
        !busy) {
      _storm.strike(frame.thunderWait);
      return;
    }
    if (!_storm.step(dt)) return;
    if (_storm.size == StormSize.blink) _startBlink();
    if (_storm.size == StormSize.whole) {
      // The breath it held goes at once, then a deep one: that was close.
      _nextSigh = 0;
      _newCycle();
    }
  }

  void _greetTheCat(StageLifeFrame frame, double dt) {
    if (_priority || busy || moody) _greeting.stop();
    if (_here == StagePlace.livingRoom) {
      _nextGreeting -= dt;
      // Between two looks, so that it interrupts none.
      if (_nextGreeting <= 0 && _hold <= dt && !_priority && !busy && !moody) {
        _nextGreeting = _between(_greetMin, _greetMax);
        _aim(_Spot.viewer, _between(2, 4));
        _greeting.start(answered: _random.nextDouble() < _catAnswerChance);
      }
    }
    if (_greeting.step(dt)) frame.catAnswers = true;
    frame.catWatched = _greeting.watched;
  }

  /// The beach: the gull's flight, the staring contest, the big waves.
  void _bySea(StageLifeFrame frame, double dt) {
    if (_here != StagePlace.beach) {
      frame.gull = GullCue.none;
      return;
    }
    final bool free = !_priority && !busy;
    _follow(frame, dt, free: free);
    final bool sits = frame.numbers['plageMouette'] == 1;
    if (!free || moody || (_contest.staring && !sits)) _contest.stop();
    _nextContest -= dt;
    if (_nextContest <= 0 &&
        _hold <= dt &&
        free &&
        !moody &&
        sits &&
        _held == null) {
      _nextContest = _between(_stareMin, _stareMax);
      _aim(_Spot.viewer, _between(2, 4));
      _contest.start(wins: _random.nextDouble() < _stareWins);
    }
    frame.gull = _contest.step(dt);

    _sinceWave += dt;
    if (!free) _wave.stop();
    if (frame.events.contains(StageLifeEvent.bigWave) &&
        free &&
        _held == null &&
        _sinceWave > _waveRest &&
        _random.nextDouble() < _waveChance) {
      _sinceWave = 0;
      _wave.start();
    }
    _wave.step(dt);
  }

  /// The forest: the squirrel, the birds, the leaf.
  void _inForest(StageLifeFrame frame, double dt) {
    if (_here != StagePlace.forestCabin) {
      frame.leafCue = LeafCue.none;
      return;
    }
    final bool free = !_priority && !busy;
    // Between two looks, so that it interrupts none.
    if (_forest.wantsLeaf && _hold <= dt && free && !moody && _held == null) {
      _aim(_Spot.viewer, _between(2, 4));
      _forest.playWithLeaf();
    }
    final bool blinks = _forest.step(
      frame,
      dt,
      free: free,
      moody: moody,
      watching: _now == squirrelLook,
      shut: _now?.lid == 1,
      head: (_headX.x, _headY.x, _roll.x - _headX.x * _turnLean),
    );
    if (blinks) _startBlink();
  }

  /// The café, the train, the hut, the ship and the greenhouse.
  void _inPlace(StageLifeFrame frame, double dt) {
    final PlaceReactions? local = _local;
    if (local == null) return;
    final bool free = !_priority && !busy && !moody;
    // Between two looks, so that it interrupts none.
    if (local.wantsHabit && _hold <= dt && free && !calm) {
      _aim(_Spot.viewer, _between(2, 4));
      local.startHabit();
    }
    final bool blinks = local.step(
      frame,
      dt,
      free: free,
      head: (_headX.x, _headY.x, _roll.x - _headX.x * _turnLean),
    );
    if (blinks) _startBlink();
  }

  /// The eyes, then the head, go with the gull when it flies.
  void _follow(StageLifeFrame frame, double dt, {required bool free}) {
    _flight = null;
    if (frame.numbers['plageVol'] != 1) {
      _flightAge = 0;
      return;
    }
    _flightAge += dt;
    final double x =
        ((frame.numbers['plageVolX'] ?? 0) - _flightX) / _flightWide;
    final double y =
        ((frame.numbers['plageVolY'] ?? 0) - _flightY) / _flightHigh;
    if (!free || _flightAge < _flightWait || x < _flightEnd) return;
    _flight = FacePose(
      headX: x.clamp(-1, 1) * .5,
      headY: (y * .6).clamp(-.3, .3),
      eyesX: x.clamp(-.85, .85),
      eyesY: y.clamp(-.7, .7),
      brow: .6,
      stiffness: 6,
    );
  }

  void _reactions(StageLifeFrame frame, double dt) {
    _reactToStorm(frame, dt);
    _greetTheCat(frame, dt);
    _bySea(frame, dt);
    _inForest(frame, dt);
    _inPlace(frame, dt);
    _sinceCrack += dt;
    if (frame.events.contains(StageLifeEvent.owlHoot)) {
      _owlWait = _between(.3, .6);
    }
    if (frame.events.contains(StageLifeEvent.fireCrack) &&
        _sinceCrack > _crackRest &&
        _looks == null &&
        _spot != _Spot.fire &&
        _random.nextDouble() < _crackChance) {
      _crackWait = _between(.18, .35);
      _sinceCrack = 0;
    }
    if (_owlWait >= 0) {
      _owlWait -= dt;
      if (_owlWait < 0 && !_priority) {
        _aim(_Spot.owl, _between(1.8, 2.8), share: .9);
        if (_random.nextDouble() < .55) _play(_Mimic.surprised);
      }
    }
    if (_crackWait >= 0) {
      _crackWait -= dt;
      // A glance: mostly the eyes.
      if (_crackWait < 0 && !_priority && _spot != _Spot.owl) {
        _aim(_Spot.fire, _between(.8, 1.4), share: .45);
      }
    }
  }

  void _lookAtTouch(double x, double y) {
    _touchX = x;
    _touchY = y;
    _touch = 1.4;
  }

  void _look(StageLifeFrame frame, double dt) {
    _touch -= dt;
    if (frame.touches.contains(StageTouch.fire)) _lookAtTouch(.75, .25);
    if (frame.touches.contains(StageTouch.owl)) _lookAtTouch(.7, -.7);
    if (frame.touches.contains(StageTouch.lamp)) {
      _lookAtTouch(frame.lampLook.$1, frame.lampLook.$2);
    }
    if (frame.touches.contains(StageTouch.cat)) _lookAtTouch(.7, .2);
    if (frame.touches.contains(StageTouch.curtain)) _lookAtTouch(.6, -.35);
    final bool priority =
        frame.fingerX.abs() + frame.fingerY.abs() > .001 || _touch > 0;

    final FacePose? held = priority ? null : _held;
    final double tx, ty, roll, gx, gy, stiffness;
    if (held != null) {
      // The look it interrupts waits, and goes on afterwards.
      tx = held.headX;
      ty = held.headY;
      roll = held.headX * _turnLean + held.lean;
      stiffness = held.stiffness;
      gx = held.eyesX;
      gy = held.eyesY;
    } else if (priority) {
      final double x = _touch > 0 ? _touchX : frame.fingerX;
      final double y = _touch > 0 ? _touchY : frame.fingerY;
      tx = x;
      ty = y;
      roll = x * .2;
      stiffness = _touch > 0 ? _touchStiffness : _fingerStiffness;
      gx = (x - _headX.x) * 1.2 + x * .9;
      gy = (y - _headY.x) * 1.2 + y * .9;
      _cx = x;
      _cy = y;
      _tx = x;
      _ty = y;
      _lead = 0;
    } else {
      // Gentle way back.
      if (_priority) _aim(_Spot.viewer, _between(1.6, 3));
      _hold -= dt;
      if (_hold <= 0) _nextSpot();
      _lead -= dt;
      if (_lead <= 0) {
        _tx = _cx * _share;
        _ty = _cy * _share;
      }
      _nextSaccade -= dt;
      if (_nextSaccade <= 0) {
        _nextSaccade = _between(.5, 1.8);
        _saccadeX = _between(-.09, .09);
        _saccadeY = _between(-.06, .06);
      }
      // Very slow drift: the head is never perfectly still.
      tx =
          _tx +
          .016 * math.sin(frame.t * .71) +
          .009 * math.sin(frame.t * 1.73 + 2);
      // The head goes back while yawning.
      final double tipBack = _mimic == _Mimic.yawn && _mimicAge < 2.1 ? -.2 : 0;
      ty =
          (_ty +
                  .012 * math.sin(frame.t * .53 + 1) +
                  .007 * math.sin(frame.t * 1.37) +
                  tipBack)
              .clamp(-.31, .31)
              .toDouble();
      final double rock = _now?.eyes == LookEyes.rocking && !calm
          ? _rockFar * math.sin(2 * math.pi * frame.t / _rockLength)
          : 0;
      roll = _tilt + _tx * _turnLean + rock;
      stiffness = _here == StagePlace.deepSpace
          ? _watchStiffness
          : _restStiffness;
      final (double eyesX, double eyesY) = _eyes(frame, dt);
      gx = eyesX.clamp(-.85, .85).toDouble();
      gy = eyesY.clamp(-.85, .85).toDouble();
    }
    _priority = priority;

    // The stiffness rises at once (the finger leads) and falls gently.
    _stiffness = stiffness > _stiffness
        ? stiffness
        : glide(_stiffness, stiffness, 2.5, dt);
    _headX.towards(tx, _stiffness, 1, dt);
    _headY.towards(ty, _stiffness, 1, dt);
    _roll.towards(roll, priority ? _stiffness : 3, 1, dt);
    final double quickness = priority ? 18 : 16;
    _eyesX = glide(_eyesX, gx.clamp(-1, 1).toDouble(), quickness, dt);
    _eyesY = glide(_eyesY, gy.clamp(-1, 1).toDouble(), quickness, dt);

    final Map<String, double> n = frame.numbers;
    n['lookX'] = _headX.x.clamp(-1, 1).toDouble();
    n['lookY'] = _headY.x.clamp(-1, 1).toDouble();
    n['roll'] = _roll.x.clamp(-1, 1).toDouble();
    n['gazeX'] = _eyesX;
    n['gazeY'] = _eyesY;
    n['parallax'] = 0; // the place never moves
  }

  // ================= small gestures of the face

  void _play(_Mimic mimic) {
    _mimic = mimic;
    _mimicAge = 0;
  }

  void _mimics(StageLifeFrame frame, double dt) {
    _mimicAge += dt;
    _sinceYawn += dt;
    if (_looks == null) _nextMimic -= dt;
    if (_nextMimic <= 0 && !_priority) {
      _nextMimic = _between(_gestureMin, _gestureMax);
      final double draw = _random.nextDouble();
      // The yawn and the exhale wait for the next breath in, which will be big.
      if (!moody && draw < .3 && _sinceYawn > _yawnRest) {
        _mimicAtSigh = _Mimic.yawn;
        _sinceYawn = 0;
      } else if (draw < .52) {
        _mimicAtSigh = _Mimic.exhale;
      } else {
        _play(draw < .76 ? _Mimic.brows : _Mimic.pout);
      }
    }
    if (moody) _mimicAtSigh = _Mimic.none;
    if (_priority || moody || _mimicAge >= _mimic.duration) {
      _mimic = _Mimic.none;
    }

    int mouth = 0;
    double brows = 0;
    final double a = _mimicAge;
    switch (_mimic) {
      case _Mimic.none:
        break;
      case _Mimic.brows:
        brows = .75;
      case _Mimic.surprised:
        brows = a > .15 ? .9 : 0;
      case _Mimic.pout:
        mouth = 1; // pressed lips
        brows = -.45;
      case _Mimic.exhale:
        mouth = a > 2.4 && a < 3.3 ? 14 : 0; // "oo": it blows out the sigh
      case _Mimic.yawn:
        mouth = a < .3
            ? 14
            : a < 2.1
            ? 13
            : a < 2.4
            ? 14
            : 0; // oo, oh, oo
        brows = a < 2.1 ? .6 : 0;
    }
    if (_held case final FacePose held when !moody) {
      mouth = held.mouth;
      brows = held.brow;
    }
    _brows = glide(_brows, brows, 10, dt);
    final FacePose? held = moody ? null : _local?.pose;
    _browTilt = glide(_browTilt, held?.browTilt ?? 0, 10, dt);
    _bend = glide(_bend, held?.bend ?? 0, 10, dt);
    frame.numbers['viseme'] = mouth.toDouble();
    frame.numbers['brow'] = _brows;
    frame.numbers['browTilt'] = _browTilt;
    frame.numbers['bendL'] = _bend;
    frame.numbers['bendR'] = _bend;
  }

  // ================= eyelids

  void _startBlink() {
    _blink = 0;
    _sinceBlink = 0;
    _nextBlink = _between(_blinkMin, _blinkMax);
    _second = _random.nextDouble() < _blinkDouble ? .32 : -1;
    if (_second > 0) {
      // The gap to the next one counts from the second beat.
      _nextBlink += _second;
      _sinceBlink = -_second;
    }
  }

  void _lids(StageLifeFrame frame, double dt) {
    _blink += dt;
    _sinceBlink += dt;
    _nextBlink -= dt;
    if (_second >= 0) {
      _second -= dt;
      if (_second < 0) _blink = 0;
    }
    // A slow blink is not cut by a quick one.
    if (_nextBlink <= 0 && !_greeting.going && !_staring) {
      _startBlink();
    }

    if (_looks == null) _nextHeaviness -= dt;
    _heavyFor -= dt;
    if (_nextHeaviness <= 0) {
      _nextHeaviness = _between(35, 80);
      _heavyFor = _between(4, 8);
    }
    _heavy = glide(
      _heavy,
      _heavyFor > 0 && !_priority && !moody ? _heavyLid : 0,
      1.2,
      dt,
    );
    // A flare: the eyes narrow.
    _squinting = glide(
      _squinting,
      ((frame.glow - 1.2) / .25).clamp(0, 1) * _squint,
      7,
      dt,
    );
    final bool yawning =
        _mimic == _Mimic.yawn && _mimicAge > .25 && _mimicAge < 2.05;
    final double held =
        _local?.pose?.lid ??
        math.max(_held?.lid ?? 0, _priority || busy ? 0 : _now?.lid ?? 0);
    _closed = glide(
      _closed,
      yawning ? .95 : math.max(held, math.max(_heavy, _squinting)),
      (_storm.going || _greeting.going) && held > .5
          ? _startleSpeed
          : _now?.lid == 1 && _held == null
          ? _drowsySpeed
          : 11,
      dt,
    );

    final double c = _blink < .07
        ? _blink / .07
        : _blink < .11
        ? 1
        : _blink < .25
        ? 1 - (_blink - .11) / .14
        : 0;
    final double base = -1 + 2 * _closed;
    frame.numbers['blink'] = base + (1 - base) * c;
  }

  // ================= breathing

  void _newCycle() {
    _phase = 0;
    if (_mimicAtSigh != _Mimic.none || _nextSigh <= 0) {
      if (_mimicAtSigh != _Mimic.none) _play(_mimicAtSigh);
      _mimicAtSigh = _Mimic.none;
      final bool calm = _looks != null;
      _nextSigh = calm
          ? _between(_calmSighMin, _calmSighMax)
          : _between(_sighMin, _sighMax);
      _cycle = _sighDuration;
      _depth = calm ? _calmSighDepth : _sighDepth;
    } else {
      _cycle = _between(_cycleMin, _cycleMax);
      _depth = _between(_depthMin, _depthMax);
    }
  }

  void _breathe(StageLifeFrame frame, double dt) {
    _nextSigh -= dt;
    final bool holds =
        _storm.holdsBreath ||
        _forest.holdsBreath ||
        (_local?.holdsBreath ?? false);
    if (!holds) _phase += dt / _cycle;
    if (_phase >= 1) _newCycle();
    // In (40 %), out (50 %), a small pause.
    final double p = _phase;
    final double shape = p < .4
        ? .5 - .5 * math.cos(math.pi * p / .4)
        : p < .9
        ? .5 + .5 * math.cos(math.pi * (p - .4) / .5)
        : 0;
    // Softens a cycle cut by a sigh.
    // By the sea it breathes with the waves.
    final double air = _here == StagePlace.beach
        ? _seaBreath * frame.tide
        : _forest.breath ?? _local?.breath ?? _depth * shape;
    _air = glide(_air, air, 9, dt);
    frame.numbers['avatar_souffle'] = _air;
    frame.numbers['lookY'] = (frame.numbers['lookY']! - .014 * _air)
        .clamp(-1, 1)
        .toDouble();
  }

  // ================= wind in the strands and the cords

  void _blow(StageLifeFrame frame, double dt) {
    final double f =
        ((frame.wind - _windThreshold) / (1 - _windThreshold) * 1.25)
            .clamp(0, 1)
            .toDouble();
    for (int i = 0; i < _strandCount; i++) {
      final double flap =
          .72 + .3 * math.sin(frame.t * (8.1 + i * 1.3) + i * 1.9);
      _strands[i].towards(f * flap * (i == 4 ? .7 : 1), 10 + i * 1.4, .32, dt);
      frame.numbers['avatar_meche$i'] = _strands[i].x;
    }
    for (int i = 0; i < _cordCount; i++) {
      final double swing =
          .7 + .28 * math.sin(frame.t * (4.3 + i * .9) + i * 2.4);
      _cords[i].towards(f * swing, 6.5 + i * 1.1, .2, dt);
      frame.numbers['avatar_cordon$i'] = _cords[i].x;
    }
  }
}
