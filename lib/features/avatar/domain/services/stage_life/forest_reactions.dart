import 'dart:math' as math;

import 'face_pose.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
// The squirrel turns towards him: how often he freezes, for how long.
const double _freezeSeen = .6, _freezeHeard = .15, _freezeRest = 40;
const double _freezeWait = .2, _freezeEnds = 2.6, _freezeLength = 3.4;
// Birds come: he listens, then finds them.
const double _birdsChance = .4, _birdsRest = 60, _birdsWait = .6;
const double _birdsFound = 2, _birdsLength = 5;
// The squirrel hides, then comes back.
const double _hideWait = .3, _searchStep = .7, _searchLength = 2.1;
const double _foundLength = 1.6, _foundOh = .4;
// The leaf he blows back up.
const double _leafFirstMin = 45, _leafFirstMax = 90;
const double _leafMin = 150, _leafMax = 270, _leafMissed = .25;
const double _leafSeen = 1.2, _leafTurn = 2.6, _leafReady = 4.6;
const double _leafUp = .3, _leafShare = 1.9, _leafLength = 3.2;
const double _lateFrom = .35, _lateTo = .8, _sulkLength = 2.4;
const double _deepBreath = 1.3;
// From the place's px to where the eyes look: his face, and how far it sees.
const double _faceX = 420, _faceY = 675, _wide = 370, _high = 560;
// The leaf falls so close to his face that the eyes go further to the side.
const double _near = 170;

enum _Act { none, freezes, listens, searches, finds, plays }

/// What the avatar does in the forest: it keeps still when the squirrel turns
/// to it, listens to the birds, looks for the squirrel that hid, and blows a
/// falling leaf back up.
class ForestReactions {
  ForestReactions(this._random);

  final math.Random _random;
  _Act _act = _Act.none;

  /// Seconds since it began, negative while it has not noticed yet.
  double _age = 0;
  double _sinceFreeze = _freezeRest, _sinceBirds = _birdsRest;
  double _nextLeaf = 0;
  bool _misses = false;

  /// How the head was when it froze.
  (double x, double y, double lean) _still = (0, 0, 0);
  double _eyesX = 0, _eyesY = 0;

  /// The avatar has just come to the forest.
  void arrive() {
    stop();
    _sinceFreeze = _freezeRest;
    _sinceBirds = _birdsRest;
    _nextLeaf = _between(_leafFirstMin, _leafFirstMax);
  }

  void stop() => _act = _Act.none;

  double _between(double a, double b) => a + (b - a) * _random.nextDouble();

  bool get _frozen => _act == _Act.freezes && _age >= 0 && _age < _freezeLength;

  /// It must not blink now.
  bool get staring =>
      _frozen ||
      (_act == _Act.plays && _age > _leafReady && _age < leafAtFace + _lateTo);

  bool get holdsBreath => _frozen && _age < _freezeEnds;

  /// The breath the leaf asks for, or null.
  double? get breath => _act != _Act.plays || _age < _leafTurn
      ? null
      : _age < leafAtFace
      ? _deepBreath
      : _age < leafAtFace + _leafShare
      ? 0
      : null;

  /// Whether it is time to play with a leaf.
  bool get wantsLeaf => _act == _Act.none && _nextLeaf <= 0;

  void playWithLeaf() {
    _nextLeaf = _between(_leafMin, _leafMax);
    _misses = _random.nextDouble() < _leafMissed;
    _start(_Act.plays);
  }

  void _start(_Act act, {double wait = 0}) {
    _act = act;
    _age = -wait;
  }

  /// Advances by [dt]. [free]: nothing else asks for the face; [watching]: it
  /// looks at the squirrel; [shut]: its eyes are shut; the rest is where the
  /// head is. True when it has to blink.
  bool step(
    StageLifeFrame frame,
    double dt, {
    required bool free,
    required bool moody,
    required bool watching,
    required bool shut,
    required (double x, double y, double lean) head,
  }) {
    _sinceFreeze += dt;
    _sinceBirds += dt;
    _nextLeaf -= dt;
    // The squirrel he scared is looked for even with a mood on the face.
    if (!free || (moody && _act != _Act.searches && _act != _Act.finds)) {
      stop();
    }
    if (free) _notice(frame, moody: moody, watching: watching, shut: shut);
    final bool blinks = _act != _Act.none && _advance(frame, dt, head);
    frame.leafCue = _act != _Act.plays
        ? LeafCue.none
        : _age >= leafAtFace && !_misses
        ? LeafCue.puffed
        : LeafCue.falls;
    return blinks;
  }

  void _notice(
    StageLifeFrame frame, {
    required bool moody,
    required bool watching,
    required bool shut,
  }) {
    final Set<StageLifeEvent> events = frame.events;
    if (events.contains(StageLifeEvent.squirrelFlees)) {
      _start(_Act.searches, wait: _hideWait);
    } else if (events.contains(StageLifeEvent.squirrelReturns)) {
      _start(_Act.finds, wait: _hideWait);
    } else if (_act != _Act.none || moody) {
      return;
    } else if (events.contains(StageLifeEvent.squirrelTurns) &&
        !shut &&
        _sinceFreeze > _freezeRest) {
      if (_random.nextDouble() < (watching ? _freezeSeen : _freezeHeard)) {
        _sinceFreeze = 0;
        _start(_Act.freezes, wait: _freezeWait);
      }
    } else if (events.contains(StageLifeEvent.birds) &&
        _sinceBirds > _birdsRest &&
        _random.nextDouble() < _birdsChance) {
      _sinceBirds = 0;
      _start(_Act.listens, wait: _birdsWait);
    }
  }

  bool _advance(
    StageLifeFrame frame,
    double dt,
    (double x, double y, double lean) head,
  ) {
    final double before = _age;
    _age += dt;
    switch (_act) {
      case _Act.none:
        break;
      case _Act.freezes:
        if (before < 0) _still = head;
        if (_age >= _freezeLength) {
          stop();
          return true;
        }
      case _Act.listens:
        final double k = frame.numbers['foretOiseaux'] ?? 0;
        _look(60 + 700 * k, 470 - 220 * k, _wide);
        if (_age >= _birdsLength || k == 0) stop();
      case _Act.searches:
        if (_age >= _searchLength) stop();
      case _Act.finds:
        if (_age >= _foundLength) stop();
      case _Act.plays:
        if (frame.leaf case final (double, double) leaf) {
          _look(leaf.$1, leaf.$2, _near);
        } else if (_age > .2) {
          stop(); // no leaf to spare
        }
        if (_age >= leafAtFace + (_misses ? _sulkLength : _leafLength)) stop();
    }
    return false;
  }

  void _look(double x, double y, double wide) {
    _eyesX = ((x - _faceX) / wide).clamp(-.8, .8);
    _eyesY = ((y - _faceY) / _high).clamp(-.8, .5);
  }

  /// The face now, or null when nothing holds it.
  FacePose? get pose => _age < 0
      ? null
      : switch (_act) {
          _Act.none => null,
          _Act.freezes => _freezes,
          _Act.listens => _listens,
          _Act.searches => _searches,
          _Act.finds => FacePose(
            headX: .2,
            headY: -.24,
            eyesX: .55,
            eyesY: -.8,
            brow: .7,
            mouth: _age < _foundOh ? 13 : 0,
            stiffness: 7,
          ),
          _Act.plays => _plays,
        };

  FacePose get _freezes => FacePose(
    headX: _still.$1,
    headY: _still.$2,
    lean: _still.$3,
    eyesX: .75,
    eyesY: -.85,
    brow: _age < _freezeEnds ? .4 : 0,
    mouth: _age < _freezeEnds ? 0 : 14, // it breathes again
    stiffness: 9,
  );

  FacePose get _listens => _age < _birdsFound
      ? const FacePose(
          headX: -.08,
          headY: -.05,
          lean: -.15,
          brow: .3,
          lid: 1,
          stiffness: 4,
        )
      : FacePose(
          headX: _eyesX * .4,
          headY: _eyesY * .45,
          eyesX: _eyesX,
          eyesY: _eyesY,
          brow: .6,
          stiffness: 5,
        );

  FacePose get _searches {
    final (double x, double y) = switch (_age ~/ _searchStep) {
      0 => (-1, -.35),
      1 => (1, -.35),
      _ => (.2, -1),
    };
    return FacePose(
      headX: x * .2,
      headY: y * .2,
      eyesX: x * .75,
      eyesY: y * .8,
      brow: -.3,
      stiffness: 7,
    );
  }

  FacePose? get _plays {
    if (_age < _leafSeen) return null;
    if (_age < _leafReady) {
      final bool turned = _age >= _leafTurn;
      return FacePose(
        headX: _eyesX * (turned ? .5 : .15),
        headY: _eyesY * (turned ? .4 : .15),
        eyesX: _eyesX,
        eyesY: _eyesY,
        brow: .3,
        stiffness: 4,
      );
    }
    final double left = _age - leafAtFace;
    return _misses ? _late(left) : _blows(left);
  }

  FacePose _blows(double left) {
    if (left < _leafUp) {
      return FacePose(
        headX: .4,
        headY: left < 0 ? .04 : .12,
        eyesX: _eyesX,
        eyesY: _eyesY,
        brow: -.2,
        lid: left < 0 ? 0 : .3,
        mouth: 14,
        stiffness: 8,
      );
    }
    if (left < _leafShare) {
      return FacePose(
        headX: .32,
        headY: -.16,
        eyesX: _eyesX,
        eyesY: _eyesY,
        brow: .9,
        stiffness: 6,
      );
    }
    return const FacePose(brow: .5, lid: .25, mouth: 7, stiffness: 5);
  }

  /// It blows when the leaf has already gone by.
  FacePose _late(double left) => FacePose(
    headX: .4,
    headY: left < _lateTo ? .06 : .2,
    eyesX: _eyesX,
    eyesY: math.max(_eyesY, left < 0 ? -.8 : .3),
    brow: left < _lateTo ? -.1 : -.3,
    mouth: left < _lateFrom
        ? 0
        : left < _lateTo
        ? 14
        : 1,
    stiffness: 5,
  );
}
