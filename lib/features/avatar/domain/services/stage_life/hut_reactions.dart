import 'dart:math' as math;

import 'place_reactions.dart';
import 'stage_life_frame.dart';

const double _deeper = .25;

/// Snow thrown at the window: it turns to it, then back to the warmth.
const List<Beat> _gust = <Beat>[
  Beat(0, headX: -.06, eyesX: -.6, eyesY: -.5, brow: .4, holds: true),
  Beat(
    .4,
    headX: -.26,
    headY: -.14,
    eyesX: -.6,
    eyesY: -.5,
    brow: .4,
    holds: true,
  ),
  Beat(3, headX: .28, headY: .1, eyesX: .65, eyesY: .35, breath: 1.2),
  Beat(4.6, headX: .28, headY: .12, lid: 1, lean: .06, breath: 0),
  Beat(7),
];

/// The lid of the kettle rattles.
const List<Beat> _kettle = <Beat>[
  Beat(0, headX: .06, eyesX: .75, brow: .2),
  Beat(.3, headX: .3, eyesX: .75, eyesY: .02, brow: .3),
  Beat(2.4),
];

/// The warmth wins: its head goes down, falls, and it starts.
const List<Beat> _sinks = <Beat>[
  Beat(0, headX: .22, headY: .08, eyesX: .6, eyesY: .35, lid: .3, stiffness: 3),
  Beat(2.2, headX: .2, headY: .14, eyesX: .5, eyesY: .4, lid: .65, brow: -.1),
  Beat(3.2, headX: .2, headY: .12, eyesX: .5, eyesY: .4, lid: .35, brow: .2),
  Beat(4.4, headX: .16, headY: .2, lean: .1, lid: 1, stiffness: 2),
];
const List<Beat> _nodsOff = <Beat>[
  ..._sinks,
  Beat(6.8, headX: .12, headY: .31, lean: .18, lid: 1, stiffness: 7),
  Beat(
    7.3,
    headY: -.14,
    eyesY: -.05,
    brow: 1,
    browTilt: .5,
    mouth: 13,
    stiffness: 14,
    holds: true,
    stares: true,
  ),
  Beat(7.8, headY: -.1, brow: .8, browTilt: .3, stiffness: 9),
  Beat(8.2, eyesX: -.6, eyesY: -.1, brow: .6, stiffness: 8, blinks: true),
  Beat(8.8, brow: .6, blinks: true),
  Beat(9.6, headY: .02, brow: .3, lid: .1, mouth: 7),
  Beat(11),
];

/// Or it sleeps a little, and opens its eyes slowly.
const List<Beat> _sleeps = <Beat>[
  ..._sinks,
  Beat(6.8, headX: .14, headY: .26, lean: .16, lid: 1, stiffness: 2),
  Beat(12.5, headX: .1, headY: .18, lean: .1, eyesY: .3, lid: .6, stiffness: 2),
  Beat(13.8, headY: -.04, brow: .4, lid: .15, breath: 1.3, stiffness: 3),
  Beat(16),
];

/// The mountain hut: the snow at the window, the kettle, and the fire that puts
/// it to sleep.
class HutReactions extends PlaceReactions {
  HutReactions(math.Random random)
    : this._(random, Chance(.5, rest: 60), Chance(.4, rest: 50));

  HutReactions._(super.random, this._snow, this._boils)
    : super(
        chances: <Chance>[_snow, _boils],
        habitFirst: (45, 90),
        habitEvery: (170, 290),
      );

  final Chance _snow, _boils;
  final Edge _gusts = Edge('foyer_rafale');
  double _steam = 0;

  @override
  void habit() => play(random.nextDouble() < _deeper ? _sleeps : _nodsOff);

  @override
  void notice(StageLifeFrame frame) {
    final bool blows = _gusts.begins(frame);
    // Steam lingers: only a new puff counts.
    final double steam = frame.numbers['foyer_vapeur'] ?? 0;
    final bool boils = steam > .3 && _steam <= .3;
    _steam = steam;
    final Set<StageTouch> touches = frame.touches;
    if (touches.contains(StageTouch.gust) ||
        blows && !going && _snow.takes(random)) {
      play(_gust, wait: .3);
    } else if (touches.contains(StageTouch.kettle) ||
        boils && !going && _boils.takes(random)) {
      play(_kettle, wait: .2);
    }
  }
}
