import 'dart:math' as math;

import 'place_reactions.dart';
import 'stage_life_frame.dart';

// Where the shuttle and the sun go, in place px.
const double _shuttleFrom = 90, _shuttleTo = 900;
const double _shuttleLow = 440, _shuttleHigh = 226;
const double _sunFrom = 180, _sunTo = 620, _horizon = 450;
const double _slow = .25;

/// An ear to the radio, then two nods: copy.
const List<Beat> _answers = <Beat>[
  Beat(0, headX: .1, lean: .18, eyesX: .6, brow: .2, holds: true, stiffness: 9),
  Beat(2, headX: .1, lean: .16, eyesX: .5, lid: .2, brow: .1, stiffness: 9),
  Beat(2.8, headY: .14, stiffness: 12),
  Beat(3.05, headY: -.02, stiffness: 12),
  Beat(3.35, headY: .12, mouth: 1, stiffness: 12),
  Beat(3.6, mouth: 1, stiffness: 9),
  Beat(4.3),
];
const List<Beat> _sees = <Beat>[
  Beat(0, still: true, eyesX: .5, eyesY: -.8, brow: .3),
  Beat(.3, still: true, eyesX: 0, eyesY: -.7, brow: .3),
  Beat(.55, still: true, eyesX: -.45, eyesY: -.55, brow: .3),
  Beat(1.1),
];

/// It shuts its eyes tight on a wish, and keeps it to itself.
const List<Beat> _wishes = <Beat>[
  Beat(0, eyesX: .4, eyesY: -.8, brow: .5, stiffness: 9),
  Beat(.35, eyesX: -.4, eyesY: -.6, brow: .7, stiffness: 9),
  Beat(.9, headY: -.2, lid: 1, mouth: 1, brow: .35, breath: 1.4, holds: true),
  Beat(3.6, headY: -.12, eyesY: -.4, lid: .3, brow: .3, breath: 0),
  Beat(4.3, brow: .8, bend: .5, mouth: 7),
  Beat(5.3, headX: .1, eyesX: .65, eyesY: -.1, lid: .2, mouth: 1),
  Beat(6.6),
];
const List<Beat> _tooLate = <Beat>[
  Beat(0, eyesX: .4, eyesY: -.8, brow: .5, stiffness: 9),
  Beat(.35, eyesX: -.4, eyesY: -.6, brow: .7, stiffness: 9),
  Beat(.9, headX: -.15, headY: -.16, eyesX: -.5, eyesY: -.5, brow: .6),
  Beat(2, headX: -.1, headY: -.1, eyesX: .3, eyesY: -.5, brow: .2),
  Beat(3, brow: -.2, browTilt: .7, bend: -.5, lid: .15, mouth: 1),
  Beat(4.4),
];

/// It watches the shuttle go by, and salutes it with a nod.
const List<Beat> _shuttle = <Beat>[
  Beat(0, follow: 0, still: true, brow: .3, stiffness: 9),
  Beat(.4, follow: .42, brow: .2, stiffness: 5),
  Beat(8.4, follow: .42, headY: .2, brow: .2, stiffness: 10),
  Beat(8.7, follow: .42, brow: .4, stiffness: 9),
  Beat(9.6),
];

/// The sun comes up over the planet.
const List<Beat> _sunrise = <Beat>[
  Beat(0, follow: 0, still: true, brow: .3, stiffness: 9),
  Beat(.4, follow: .5, brow: .4, stiffness: 5),
  Beat(2.4, follow: .5, brow: .2, lid: .25, breath: 1.3),
  Beat(5, follow: .5, lid: .3),
  Beat(7.5),
];

/// The ship: on watch. It answers the radio, sees the shuttle by, the sun
/// come up, and wishes on a meteor.
class ShipReactions extends PlaceReactions {
  ShipReactions(math.Random random)
    : this._(
        random,
        radio: Chance(.7, rest: 40),
        shuttle: Chance(.8, rest: 60),
        sun: Chance(.5, rest: 120),
        meteor: Chance(.35, rest: 30),
        wish: Chance(.2, rest: 150),
      );

  ShipReactions._(
    super.random, {
    required Chance radio,
    required Chance shuttle,
    required Chance sun,
    required Chance meteor,
    required Chance wish,
  }) : _radio = radio,
       _flies = shuttle,
       _rises = sun,
       _meteor = meteor,
       _wish = wish,
       super(chances: <Chance>[radio, shuttle, sun, meteor, wish]);

  final Chance _radio, _flies, _rises, _meteor, _wish;
  final Edge _calls = Edge('vaisseauRadio');
  final Edge _passes = Edge('vaisseauNavette');
  final Edge _sun = Edge('vaisseauSoleil');
  final Edge _falls = Edge('vaisseauMeteore');

  @override
  void notice(StageLifeFrame frame) {
    final bool calls = _calls.begins(frame), flies = _passes.begins(frame);
    final bool rises = _sun.begins(frame), falls = _falls.begins(frame);
    if (going) return;
    if (flies) {
      // The shuttle calls as it comes: one of the two is enough.
      if (_flies.takes(random)) play(_shuttle, wait: 1);
    } else if (calls) {
      if (_radio.takes(random)) play(_answers, wait: .2);
    } else if (falls) {
      if (_wish.takes(random)) {
        play(random.nextDouble() < _slow ? _tooLate : _wishes, wait: .15);
      } else if (_meteor.takes(random)) {
        play(_sees, wait: .15);
      }
    } else if (rises && _rises.takes(random)) {
      play(_sunrise, wait: 1.5);
    }
  }

  @override
  (double, double)? followed(StageLifeFrame frame) {
    final Map<String, double> n = frame.numbers;
    if (n['vaisseauNavette'] case final double at when at > 0) {
      return (
        _shuttleFrom + (_shuttleTo - _shuttleFrom) * at,
        _shuttleLow + (_shuttleHigh - _shuttleLow) * n['vaisseauNavetteY']!,
      );
    }
    if ((n['vaisseauSoleil'] ?? 0) == 0) return null;
    return (_sunFrom + (_sunTo - _sunFrom) * n['vaisseauSoleilX']!, _horizon);
  }
}
