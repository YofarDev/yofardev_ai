import 'dart:math' as math;

import 'place_reactions.dart';
import 'stage_life_frame.dart';

// Where the passer-by's umbrella is, in place px, from one side to the other.
const double _passFrom = 205, _passTo = 620, _umbrella = 460;
// Someone it knows, among those who pass; it may be mistaken.
const double _wrong = .25;

const List<Beat> _watches = <Beat>[
  Beat(0, follow: 0, still: true, brow: .15),
  Beat(.4, follow: .42, brow: .15),
  Beat(5.6),
];

/// Chin up and a flash of the brows, then a small nod to the user.
const List<Beat> _greets = <Beat>[
  Beat(0, follow: .1, brow: .2),
  Beat(1.2, follow: .5, brow: .2),
  Beat(2.4, follow: .5, headY: -.16, brow: .95, stiffness: 9),
  Beat(2.75, follow: .5, brow: .3, stiffness: 7),
  Beat(5.6, brow: .5),
  Beat(6.1, headY: .13, brow: .4, stiffness: 9),
  Beat(6.35, brow: .4, bend: .4, mouth: 7, stiffness: 7),
  Beat(7.6),
];
const List<Beat> _mistakes = <Beat>[
  Beat(0, follow: .1, brow: .2),
  Beat(1.2, follow: .5, brow: .2),
  Beat(2.4, follow: .5, headY: -.16, brow: .95, stiffness: 9),
  Beat(2.75, follow: .5, brow: .5, stiffness: 7),
  Beat(
    3.6,
    headX: .05,
    headY: .12,
    eyesY: .6,
    brow: -.2,
    browTilt: .7,
    bend: -.4,
    lid: .3,
    mouth: 1,
  ),
  Beat(5.2, eyesY: .1, brow: -.1, browTilt: .6, bend: -.2, mouth: 1),
  Beat(6),
];

/// It waits by the machine, smells the coffee, blows on it.
const List<Beat> _coffee = <Beat>[
  Beat(0, headX: .34, eyesX: .8, brow: .3),
  Beat(5.4, headX: .3, headY: .06, eyesX: .65, eyesY: .3, brow: .5),
  Beat(6.3, headX: .28, headY: -.1, lid: 1, brow: .25, breath: 1.4),
  Beat(8, headX: .28, headY: .06, eyesX: .6, eyesY: .3, lid: .3, mouth: 14),
  Beat(8.8, brow: .5, bend: .5, mouth: 7),
  Beat(10.2),
];

/// Nobody drank it.
const List<Beat> _cold = <Beat>[
  Beat(0, headX: .26, headY: .12, eyesX: .65, eyesY: .35, brow: -.35, lid: .2),
  Beat(
    1.5,
    headX: .24,
    headY: .14,
    eyesX: .6,
    eyesY: .4,
    brow: -.3,
    browTilt: .8,
    bend: -.5,
    mouth: 1,
  ),
  Beat(2.7, brow: .3, browTilt: .8, bend: -.4, mouth: 1),
  Beat(4),
];

/// The café: it watches the people in the street, greets one it knows, and
/// takes an interest in the coffee.
class CafeReactions extends PlaceReactions {
  CafeReactions(math.Random random) : this._(random, _regulars, _passers);

  CafeReactions._(super.random, this._regular, this._passer)
    : super(chances: <Chance>[_regular, _passer]);

  static Chance get _regulars => Chance(.28, rest: 120);
  static Chance get _passers => Chance(.6, rest: 30);

  final Chance _regular, _passer;
  final Edge _somebody = Edge('cafePassant');
  final Edge _machine = Edge('cafeVapeur');
  final Edge _steam = Edge('cafeFumet');

  @override
  void notice(StageLifeFrame frame) {
    final bool cools =
        _steam.ends(frame) && (frame.numbers['cafeServie'] ?? 0) > 0;
    final bool passes = _somebody.begins(frame);
    if (_machine.begins(frame)) {
      play(_coffee);
    } else if (cools) {
      // Even in the middle of watching the street: this happens once a cup.
      play(_cold);
    } else if (passes && !going) {
      if (_regular.takes(random)) {
        play(random.nextDouble() < _wrong ? _mistakes : _greets, wait: 1.2);
      } else if (_passer.takes(random)) {
        play(_watches, wait: 1.4);
      }
    }
  }

  @override
  (double, double)? followed(StageLifeFrame frame) {
    final double at = frame.numbers['cafePassant'] ?? 0;
    if (at == 0) return null;
    return (_passFrom + (_passTo - _passFrom) * at, _umbrella);
  }
}
