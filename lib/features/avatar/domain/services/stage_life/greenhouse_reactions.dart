import 'dart:math' as math;

import 'place_reactions.dart';
import 'stage_life_frame.dart';

const double _butLost = .25;
// The sneeze blows its own hair about: when, how long, how strong.
const double _sneezeAt = 2.4, _puffLength = .4, _puff = .9;

/// It follows the butterfly, keeps still while it rests, and sees it off.
/// The visit is `GreenhouseLife`'s: 6.5 s in, 5.5 s on the pot, 5 s out.
const List<Beat> _butterfly = <Beat>[
  Beat(0, follow: 0, still: true, brow: .2),
  Beat(.8, follow: .4, brow: .4),
  Beat(5.6, follow: .4, brow: .5, stares: true, holds: true),
  Beat(9, follow: .4, brow: .3, breath: 0),
  Beat(11.15, follow: .4, brow: .85, mouth: 13, stiffness: 8),
  Beat(11.55, follow: .4, brow: .6),
  Beat(13.6, brow: .4, mouth: 7),
  Beat(14.8),
];
const List<Beat> _drop = <Beat>[
  Beat(0, still: true, eyesX: .8, eyesY: .4, blinks: true),
  Beat(1.2),
];

/// The user stirs the basin.
const List<Beat> _stirred = <Beat>[
  Beat(0, headX: .1, eyesX: .8, eyesY: .4, brow: .3),
  Beat(.3, headX: .3, headY: .14, eyesX: .8, eyesY: .4, brow: .3),
  Beat(2.4),
];
const List<Beat> _tickle = <Beat>[
  Beat(
    0,
    headY: -.04,
    eyesX: .25,
    eyesY: -.3,
    brow: .4,
    browTilt: .4,
    lid: .3,
    holds: true,
  ),
  Beat(
    .9,
    headY: -.2,
    brow: .8,
    browTilt: .9,
    bend: -.6,
    lid: .6,
    mouth: 13,
    breath: 1.3,
  ),
  Beat(
    1.6,
    headY: -.3,
    brow: 1,
    browTilt: 1,
    bend: -1,
    lid: .9,
    mouth: 13,
    breath: 1.6,
    stares: true,
  ),
];
const List<Beat> _sneezes = <Beat>[
  ..._tickle,
  Beat(
    _sneezeAt,
    headY: .31,
    brow: -.9,
    browTilt: -.6,
    lid: 1,
    mouth: 14,
    breath: 0,
    stiffness: 18,
  ),
  Beat(
    2.7,
    headY: .31,
    brow: -.7,
    browTilt: -.4,
    bend: -.5,
    lid: 1,
    mouth: 1,
    stiffness: 9,
  ),
  Beat(
    3.15,
    headY: .12,
    browTilt: .5,
    bend: -.3,
    lid: .6,
    mouth: 1,
    stiffness: 6,
  ),
  Beat(3.7, headY: .03, eyesY: .2, brow: .2, blinks: true),
  Beat(4.3, brow: .6, mouth: 7),
  Beat(5.6),
];

/// It does not come.
const List<Beat> _nearly = <Beat>[
  ..._tickle,
  Beat(_sneezeAt, headY: -.1, eyesY: -.2, brow: .1, lid: .3, breath: 0),
  Beat(3.4, brow: -.2, browTilt: .5, bend: -.6, lid: .3, mouth: 1),
  Beat(5.2),
];

/// The greenhouse: the butterfly, the drops, and the pollen that makes it
/// sneeze.
class GreenhouseReactions extends PlaceReactions {
  GreenhouseReactions(math.Random random)
    : this._(random, Chance(.6, rest: 60), Chance(.2, rest: 45));

  GreenhouseReactions._(super.random, this._visits, this._drips)
    : super(
        chances: <Chance>[_visits, _drips],
        habitFirst: (45, 90),
        habitEvery: (170, 290),
      );

  final Chance _visits, _drips;
  final Edge _wings = Edge('serrePapillonX');

  /// Since the last sneeze began.
  double _sinceSneeze = 9;

  @override
  void habit() {
    final bool lost = random.nextDouble() < _butLost;
    if (!lost) _sinceSneeze = 0;
    play(lost ? _nearly : _sneezes);
  }

  @override
  void stop() {
    super.stop();
    _sinceSneeze = 9;
  }

  @override
  bool step(
    StageLifeFrame frame,
    double dt, {
    required bool free,
    required (double x, double y, double lean) head,
  }) {
    final bool blinks = super.step(frame, dt, free: free, head: head);
    _sinceSneeze += dt;
    if (_sinceSneeze >= _sneezeAt && _sinceSneeze < _sneezeAt + _puffLength) {
      frame.wind = math.max(frame.wind, _puff);
    }
    return blinks;
  }

  @override
  void notice(StageLifeFrame frame) {
    final bool comes = _wings.begins(frame);
    if (frame.touches.contains(StageTouch.water)) {
      play(_stirred, wait: .1);
    } else if (going) {
      return;
    } else if (comes) {
      if (_visits.takes(random)) play(_butterfly, wait: .9);
    } else if (frame.sounds.contains(StageSound.drip) && _drips.takes(random)) {
      play(_drop);
    }
  }

  @override
  (double, double)? followed(StageLifeFrame frame) {
    final double x = frame.numbers['serrePapillonX'] ?? -60;
    return x <= -60 ? null : (x, frame.numbers['serrePapillonY']!);
  }
}
