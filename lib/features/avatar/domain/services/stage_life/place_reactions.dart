import 'dart:math' as math;

import 'face_pose.dart';
import 'stage_life_frame.dart';

// From the place's px to where the eyes look: his face, and how far it sees.
const double _faceX = 420, _faceY = 675, _wide = 370, _high = 560;
const double _farX = .8, _farUp = .8, _farDown = .5;
const double _headX = .4, _headY = .3;

/// One moment of a reaction: the face from [at] (seconds) until the next beat.
/// The last beat of a list is only its end.
class Beat {
  const Beat(
    this.at, {
    this.headX = 0,
    this.headY = 0,
    this.lean = 0,
    this.eyesX = 0,
    this.eyesY = 0,
    this.brow = 0,
    this.browTilt = 0,
    this.bend = 0,
    this.lid = 0,
    this.mouth = 0,
    this.stiffness = 5,
    this.follow,
    this.still = false,
    this.blinks = false,
    this.stares = false,
    this.holds = false,
    this.breath,
  });

  final double at;

  /// As in [FacePose].
  final double headX,
      headY,
      lean,
      eyesX,
      eyesY,
      brow,
      browTilt,
      bend,
      lid,
      stiffness;
  final int mouth;

  /// The eyes are on what moves, and the head goes this share of the way.
  final double? follow;

  /// Only the eyes move: the head stays as the reaction found it.
  final bool still;

  /// It blinks when the beat begins, or not at all during it.
  final bool blinks, stares;

  /// It holds its breath, or breathes to this depth (0: all out).
  final bool holds;
  final double? breath;
}

/// How often something that happens gets a reaction, and the rest after one.
class Chance {
  Chance(this.share, {required this.rest}) : _since = rest;

  final double share, rest;
  double _since;

  void reset() => _since = rest;

  void pass(double dt) => _since += dt;

  bool takes(math.Random random) {
    if (_since < rest || random.nextDouble() >= share) return false;
    _since = 0;
    return true;
  }
}

/// What the avatar does in one place about what happens there, and the small
/// thing it does there now and then: lists of [Beat]s, one at a time.
abstract class PlaceReactions {
  PlaceReactions(
    this.random, {
    this.chances = const <Chance>[],
    this.habitFirst,
    this.habitEvery,
  });

  final math.Random random;

  /// Every [Chance] of the place, for their rests.
  final List<Chance> chances;

  /// When the habit comes, then how long until the next (null: it has none, or
  /// something sets it off).
  final (double, double)? habitFirst, habitEvery;

  double _habitIn = double.infinity;
  List<Beat>? _beats;
  double _age = 0, _eyesX = 0, _eyesY = 0;
  Beat? _now;

  /// How the head was when the reaction began.
  (double x, double y, double lean) _still = (0, 0, 0);

  /// The avatar has just come to the place.
  void arrive() {
    stop();
    for (final Chance chance in chances) {
      chance.reset();
    }
    _habitIn = _between(habitFirst);
  }

  void stop() {
    _beats = null;
    _now = null;
  }

  double _between((double, double)? range) => range == null
      ? double.infinity
      : range.$1 + (range.$2 - range.$1) * random.nextDouble();

  bool get going => _beats != null;

  /// It must not blink now.
  bool get staring => _now?.stares ?? false;
  bool get holdsBreath => _now?.holds ?? false;
  double? get breath => _now?.breath;

  /// Whether it is time for the habit.
  bool get wantsHabit => !going && _habitIn <= 0;

  void startHabit() {
    _habitIn = _between(habitEvery);
    habit();
  }

  /// Begins the habit of the place.
  void habit() {}

  /// Something happens in the place: [play] what it calls for.
  void notice(StageLifeFrame frame);

  /// Where the thing it follows is, in place px (null: not there).
  (double, double)? followed(StageLifeFrame frame) => null;

  /// Plays [beats] after [wait] seconds.
  void play(List<Beat> beats, {double wait = 0}) {
    _beats = beats;
    _age = -wait;
    _now = null;
  }

  /// Advances by [dt]. [free]: nothing else asks for the face; [head]: where
  /// the head is. True when it has to blink.
  bool step(
    StageLifeFrame frame,
    double dt, {
    required bool free,
    required (double x, double y, double lean) head,
  }) {
    for (final Chance chance in chances) {
      chance.pass(dt);
    }
    _habitIn -= dt;
    if (!free) stop();
    // Even when it is not free: what has begun must not count later.
    notice(frame);
    if (!free) stop();
    final List<Beat>? beats = _beats;
    if (beats == null) return false;
    _age += dt;
    if (_age >= beats.last.at) {
      stop();
      return false;
    }
    if (followed(frame) case final (double, double) at) {
      _eyesX = ((at.$1 - _faceX) / _wide).clamp(-_farX, _farX);
      _eyesY = ((at.$2 - _faceY) / _high).clamp(-_farUp, _farDown);
    }
    final Beat? before = _now;
    if (before == null) _still = head;
    _now = beats.lastWhereOrNull((Beat beat) => beat.at <= _age);
    return _now != before && (_now?.blinks ?? false);
  }

  /// The face now, or null when nothing holds it.
  FacePose? get pose {
    final Beat? now = _now;
    if (now == null) return null;
    final double? follow = now.follow;
    final (double x, double y, double lean) still = _still;
    return FacePose(
      headX: now.still
          ? still.$1
          : follow == null
          ? now.headX
          : (_eyesX * follow).clamp(-_headX, _headX),
      headY: now.still
          ? still.$2
          : follow == null
          ? now.headY
          : (_eyesY * follow + now.headY).clamp(-_headY, _headY),
      lean: now.still ? still.$3 : now.lean,
      eyesX: follow == null ? now.eyesX : _eyesX,
      eyesY: follow == null ? now.eyesY : _eyesY,
      brow: now.brow,
      browTilt: now.browTilt,
      bend: now.bend,
      lid: now.lid,
      mouth: now.mouth,
      stiffness: now.stiffness,
    );
  }
}

extension on List<Beat> {
  Beat? lastWhereOrNull(bool Function(Beat beat) test) {
    for (int i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}

/// Sees a number leave 0, or come back to it.
class Edge {
  Edge(this.name);

  final String name;
  bool _on = false;

  /// True on the frame it leaves 0.
  bool begins(StageLifeFrame frame) => _changes(frame) && _on;

  /// True on the frame it comes back to 0.
  bool ends(StageLifeFrame frame) => _changes(frame) && !_on;

  bool _changes(StageLifeFrame frame) {
    final bool on = (frame.numbers[name] ?? 0) > .001;
    final bool changes = on != _on;
    _on = on;
    return changes;
  }
}
