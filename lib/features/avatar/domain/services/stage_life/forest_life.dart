import 'dart:math' as math;

import 'covering_life.dart';
import 'life_tools.dart';
import 'stage_life_frame.dart';

// ---- settings (seconds, unless said otherwise)
// The last leaf is the avatar's: golden and larger, so that the game is seen.
const int _leafCount = 11, _gameLeaf = _leafCount - 1;
const double _leafMin = 4, _leafMax = 10;
const int _shaken = 7;
// Where leaves come off: along the big branch, in place px.
const double _branchLeft = 235, _branchRight = 560;
const double _branchTop = 120, _branchBottom = 235;
const double _ground = 1120, _hidden = -80;
// The leaf the avatar plays with: from the branch to the side of its face, then
// how far up it is blown, and how long that takes.
const Spot _playFrom = (530, 215), _playTo = (543, 727);
const double _playSway = 34, _puffUp = 160, _puffSide = 46, _puffLength = 1.1;
const double _birdsMin = 25, _birdsMax = 60, _birdsLength = 15;
const double _lampLevel = .75, _guttersLength = 1.6;
const double _raysLevel = .5;
// The squirrel: its spot, the hops of its way out, how long it stays away.
const Spot _spot = (560, 185);
const List<Spot> _way = <Spot>[
  _spot,
  (520, 148),
  (490, 108),
  (465, 70),
  (440, 30),
];
const double _hopOut = .2, _hopBack = .32, _hopHeight = 16;
const double _awayMin = 8, _awayMax = 16;
const double _turnMin = 7, _turnMax = 18;
const double _flickMin = 2.5, _flickMax = 7, _flickLength = .8;

const PlaceLight _shade = (
  lit: 0xFFF4F2CE,
  shade: 0xFF7F9E94,
  rim: 0xFFFFF0B0,
  rimStrength: .66,
);

/// What the squirrel is doing.
enum _Squirrel { sits, flees, away, returns }

class _Leaf {
  bool falls = false;
  double x = 0, y = _hidden, age = 0;
  double speed = 0, sway = 0, phase = 0, spin = 0;
}

/// The forest cabin by day: wind in the branches, rays of sun, leaves that
/// fall, birds, and a squirrel that runs away when it is touched.
///
/// Under reduced motion the squirrel stays, only its tail moves, no leaf falls
/// by itself and the branches barely sway.
class ForestLife extends CoveringLife {
  ForestLife(int seed) : this._(math.Random(seed));

  ForestLife._(this._random)
    : _leaf = Now(_random, _leafMin, _leafMax, first: 2),
      _flock = Now(_random, _birdsMin, _birdsMax, first: 8),
      _turns = Now(_random, _turnMin, _turnMax),
      _flicks = Now(_random, _flickMin, _flickMax),
      super(
        place: StagePlace.forestCabin,
        opacity: 'bgForet',
        light: _shade,
        touches: const <StageTouch>{
          StageTouch.squirrel,
          StageTouch.branch,
          StageTouch.lamp,
        },
      );

  final math.Random _random;
  final Now _leaf, _flock, _turns, _flicks;
  final Passing _birds = Passing(_birdsLength);
  final Shake _shake = Shake(perSecond: 2.6, fade: 1.9);
  final List<_Leaf> _leaves = List<_Leaf>.generate(
    _leafCount,
    (int _) => _Leaf(),
  );

  /// The leaf the avatar plays with, and since when it was blown up.
  _Leaf? _played;
  Spot _blownFrom = _playTo;
  double _blown = -1;

  double _gutters = _guttersLength;

  _Squirrel _squirrel = _Squirrel.sits;
  double _age = 0, _awayFor = 0;

  /// -1: it looks to the left.
  double _side = -1;
  double _flickAge = _flickLength;

  @override
  void advance(StageLifeFrame frame) {
    _wind(frame);
    _sun(frame);
    _play(frame);
    _fall(frame);
    _squirrelLife(frame);
    if (_flock.comes(frame.dt) && !calm) {
      _birds.start();
      frame.events.add(StageLifeEvent.birds);
    }
    frame.numbers['foretOiseaux'] = _birds.advance(frame.dt);
  }

  void _wind(StageLifeFrame frame) {
    if (frame.touches.contains(StageTouch.branch)) {
      frame.sounds.add(StageSound.leaves);
      _shake.start(calm ? .25 : 1);
      if (!calm) {
        for (int i = 0; i < _shaken; i++) {
          _drop(late: i * .09);
        }
      }
    }
    final double shake = _shake.advance(frame.dt);
    final double wind = frame.wind;
    double sway(double pace, double phase) =>
        (wind - .3) * .8 + (.12 + .6 * wind) * math.sin(frame.t * pace + phase);
    final Map<String, double> n = frame.numbers;
    n['foretVentA'] = (sway(1.15, 0) + shake).clamp(-1.4, 1.4).toDouble();
    n['foretVentB'] = (sway(1.4, 1.3) - .9 * shake).clamp(-1.4, 1.4).toDouble();
    n['foretVentC'] = sway(.95, 2.4).clamp(-1, 1).toDouble();
  }

  void _sun(StageLifeFrame frame) {
    final double t = frame.t;
    final double moves = calm ? .3 : 1;
    final Map<String, double> n = frame.numbers;
    n['foretRayonA'] = _raysLevel + moves * .16 * math.sin(t * .41);
    n['foretRayonB'] = _raysLevel + moves * .16 * math.sin(t * .33 + 2);
    n['foretTaches'] = .3 + moves * .07 * math.sin(t * .47 + 1);
    n['foretPoussiere'] = .8;
    // The lantern behind the cabin's window.
    if (frame.touches.contains(StageTouch.lamp)) _gutters = 0;
    _gutters = math.min(_guttersLength, _gutters + frame.dt);
    final double dip = calm ? 0 : bump(_gutters, _guttersLength);
    final double flame = calm ? 0 : flicker(t);
    n['foretLampe'] =
        (_lampLevel + .06 * flame - dip * (.35 + .35 * flicker(t * 3)))
            .clamp(0, 1)
            .toDouble();
  }

  /// The avatar plays with a leaf: it falls past its face, and goes back up when
  /// it is blown at. Afterwards it falls like the others.
  void _play(StageLifeFrame frame) {
    if (frame.leafCue == LeafCue.none || calm) {
      _played = null;
      frame.leaf = null;
      return;
    }
    if (_played == null) {
      final _Leaf leaf = _leaves[_gameLeaf];
      if (leaf.falls) return;
      _played = _letGo(leaf);
      _blown = -1;
    }
    final _Leaf leaf = _played!;
    if (frame.leafCue == LeafCue.puffed && _blown < 0) {
      _blown = 0;
      _blownFrom = (leaf.x, leaf.y);
    }
    if (_blown >= 0) {
      _blown += frame.dt;
      // Fast at first, then it hangs in the air and falls again.
      final double k = math.sin(
        math.pi / 2 * math.min(1, _blown / _puffLength),
      );
      if (_blown < _puffLength) {
        leaf
          ..age += frame.dt * 2
          ..x = _blownFrom.$1 + _puffSide * k
          ..y = _blownFrom.$2 - _puffUp * k;
      }
    } else if (leaf.age < leafAtFace) {
      final double k = (leaf.age + frame.dt) / leafAtFace;
      leaf
        ..x =
            _playFrom.$1 +
            (_playTo.$1 - _playFrom.$1) * k +
            _playSway * (1 - k) * math.sin(leaf.age * 1.9)
        ..y = _playFrom.$2 + (_playTo.$2 - _playFrom.$2) * k;
    }
    frame.leaf = (leaf.x, leaf.y);
  }

  /// Whether the avatar's game moves [leaf].
  bool _isLed(_Leaf leaf) =>
      leaf == _played &&
      (_blown >= 0 ? _blown < _puffLength : leaf.age < leafAtFace);

  void _drop({double late = 0}) {
    final _Leaf? leaf = _leaves
        .take(_gameLeaf)
        .where((_Leaf l) => !l.falls)
        .firstOrNull;
    if (leaf != null) _letGo(leaf, late: late);
  }

  _Leaf _letGo(_Leaf leaf, {double late = 0}) {
    return leaf
      ..falls = true
      ..age = -late
      ..x = _branchLeft + (_branchRight - _branchLeft) * _random.nextDouble()
      ..y = _branchTop + (_branchBottom - _branchTop) * _random.nextDouble()
      ..speed = 62 + 45 * _random.nextDouble()
      ..sway = 18 + 26 * _random.nextDouble()
      ..phase = 2 * math.pi * _random.nextDouble()
      ..spin = (_random.nextBool() ? 1 : -1) * (.5 + .8 * _random.nextDouble());
  }

  void _fall(StageLifeFrame frame) {
    if (_leaf.comes(frame.dt) && !calm) _drop();
    final Map<String, double> n = frame.numbers;
    for (int i = 0; i < _leafCount; i++) {
      final _Leaf leaf = _leaves[i];
      if (leaf.falls) {
        leaf.age += frame.dt;
        if (leaf.age > 0 && !_isLed(leaf)) {
          // It slides from side to side, slower at the end of each slide.
          final double swing = math.sin(leaf.age * 1.9 + leaf.phase);
          leaf
            ..y += frame.dt * leaf.speed * (1.25 - .6 * swing * swing)
            ..x += frame.dt * (frame.wind * 34 + leaf.sway * swing);
        }
        if (leaf.y > _ground) {
          leaf
            ..falls = false
            ..y = _hidden;
        }
      }
      final bool shows = leaf.falls && leaf.age > 0;
      n['foretFeuille${i}X'] = leaf.x;
      n['foretFeuille${i}Y'] = shows ? leaf.y : _hidden;
      n['foretFeuille${i}R'] =
          leaf.phase +
          leaf.age * leaf.spin +
          .5 * math.sin(leaf.age * 1.9 + leaf.phase);
      final double turn = math.cos(leaf.age * 2.3 + leaf.phase);
      // The avatar's leaf is never seen edge-on: it would vanish.
      n['foretFeuille${i}T'] = i == _gameLeaf ? .75 + .25 * turn : turn;
    }
  }

  void _squirrelLife(StageLifeFrame frame) {
    _age += frame.dt;
    final double hop = _squirrel == _Squirrel.returns ? _hopBack : _hopOut;
    switch (_squirrel) {
      case _Squirrel.sits:
        if (frame.touches.contains(StageTouch.squirrel)) {
          if (calm) {
            _flickAge = 0;
          } else {
            frame.sounds.add(StageSound.scurry);
            _side = -1;
            frame.events.add(StageLifeEvent.squirrelFlees);
            _turnTo(_Squirrel.flees);
          }
        }
      case _Squirrel.flees:
        if (_age >= hop * (_way.length - 1)) {
          _awayFor = _awayMin + (_awayMax - _awayMin) * _random.nextDouble();
          _turnTo(_Squirrel.away);
        }
      case _Squirrel.away:
        if (_age >= _awayFor) {
          _side = 1;
          frame.events.add(StageLifeEvent.squirrelReturns);
          _turnTo(_Squirrel.returns);
        }
      case _Squirrel.returns:
        if (_age >= hop * (_way.length - 1)) _turnTo(_Squirrel.sits);
    }
    final Map<String, double> n = frame.numbers;
    n['foretEcureuil'] = _squirrel == _Squirrel.away ? 0 : 1;
    if (_squirrel == _Squirrel.flees || _squirrel == _Squirrel.returns) {
      _run(n, _squirrel == _Squirrel.flees ? _hopOut : _hopBack);
    } else {
      _sit(frame);
    }
    n['foretEcureuilSens'] = _side;
  }

  void _turnTo(_Squirrel next) {
    _squirrel = next;
    _age = 0;
  }

  /// One hop after the other along [_way], tilted like the branch.
  void _run(Map<String, double> n, double hop) {
    final bool out = _squirrel == _Squirrel.flees;
    final int last = _way.length - 2;
    final double at = _age / hop;
    final int step = at.floor().clamp(0, last);
    final double k = (at - step).clamp(0, 1).toDouble();
    final Spot from = out ? _way[step] : _way[_way.length - 1 - step];
    final Spot to = out ? _way[step + 1] : _way[_way.length - 2 - step];
    final double dx = to.$1 - from.$1, dy = to.$2 - from.$2;
    n['foretEcureuilX'] = from.$1 + dx * k;
    n['foretEcureuilY'] = from.$2 + dy * k - _hopHeight * math.sin(math.pi * k);
    n['foretEcureuilR'] =
        (_side < 0 ? math.atan2(-dy, -dx) : math.atan2(dy, dx)) * .8;
    n['foretEcureuilPose'] = k < .62 ? 1 : 2;
    n['foretEcureuilQueue'] = 0;
    n['foretEcureuilSouffle'] = 0;
  }

  void _sit(StageLifeFrame frame) {
    if (_turns.comes(frame.dt) && !calm) {
      _side = -_side;
      if (_side < 0) frame.events.add(StageLifeEvent.squirrelTurns);
    }
    if (_flicks.comes(frame.dt)) _flickAge = 0;
    _flickAge = math.min(_flickLength, _flickAge + frame.dt);
    final double flick =
        bump(_flickAge, _flickLength) * math.sin(_flickAge * 17);
    final Map<String, double> n = frame.numbers;
    n['foretEcureuilX'] = _spot.$1;
    n['foretEcureuilY'] = _spot.$2;
    n['foretEcureuilR'] = 0;
    n['foretEcureuilPose'] = 0;
    n['foretEcureuilQueue'] = .05 * math.sin(frame.t * 1.6) + .2 * flick;
    n['foretEcureuilSouffle'] = .5 - .5 * math.cos(frame.t * 4.2);
  }
}
