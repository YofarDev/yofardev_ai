import 'place_reactions.dart';
import 'stage_life_frame.dart';

// From the first dark at the window to the light coming back: about seven
// seconds (`TrainLife`).
const double _darkWait = 1.1;
const double _teeth = .7, _proud = .25;

/// Its ears pop: pressed lips, a stretch of the jaw, it swallows.
const List<Beat> _ears = <Beat>[
  Beat(0, lid: .6, brow: .2),
  Beat(.3, lid: .1),
  Beat(.8, mouth: 1, brow: -.3, browTilt: .4, bend: -.5),
  Beat(1.3, headY: -.08, mouth: 13, lid: .6, brow: .3, stiffness: 7),
  Beat(1.75, headY: .06, mouth: 1, lid: .2, stiffness: 7),
];

/// Daylight again.
const List<Beat> _daylight = <Beat>[
  Beat(7, headX: .2, headY: -.06, eyesX: .5, eyesY: -.2, lid: .6, brow: -.1),
  Beat(7.8, headX: .22, headY: -.08, eyesX: .55, eyesY: -.25, brow: .4),
  Beat(8.8),
];
const List<Beat> _tunnel = <Beat>[
  ..._ears,
  Beat(2.3, headX: .2, headY: -.04, eyesX: .5, eyesY: -.1),
  ..._daylight,
];

/// It looks at its teeth in the dark window, and is caught.
const List<Beat> _caught = <Beat>[
  ..._ears,
  Beat(2.3, headX: .28, lean: .08, eyesX: .6, eyesY: -.05, brow: .2),
  Beat(3, headX: .24, headY: -.06, lean: -.14, eyesX: .6, eyesY: -.05),
  Beat(
    3.6,
    headX: .26,
    headY: -.05,
    eyesX: .6,
    eyesY: -.05,
    brow: .7,
    mouth: 7,
    stares: true,
  ),
  Beat(4.8, headX: .22, brow: .8, mouth: 7, stares: true, holds: true),
  Beat(5.4, headY: .1, brow: .6, lid: .2, mouth: 1, stiffness: 7),
  Beat(6.2, headX: -.25, headY: -.05, eyesX: -.6, eyesY: -.25),
  ..._daylight,
];

/// Or it is quite happy with what it sees.
const List<Beat> _pleased = <Beat>[
  ..._ears,
  Beat(2.3, headX: .28, lean: .08, eyesX: .6, eyesY: -.05, brow: .2),
  Beat(3, headX: .24, headY: -.06, lean: -.14, eyesX: .6, eyesY: -.05),
  Beat(3.8, headX: .26, eyesX: .6, eyesY: -.05, brow: .6, bend: .6, mouth: 7),
  Beat(5, headX: .26, headY: .12, eyesX: .6, brow: .4, stiffness: 8),
  Beat(5.3, headX: .26, headY: -.02, eyesX: .6, brow: .4, stiffness: 7),
  ..._daylight,
];

/// The train: what it does in the dark of a tunnel.
class TrainReactions extends PlaceReactions {
  TrainReactions(super.random);

  final Edge _enters = Edge('trainTunnel');

  @override
  void notice(StageLifeFrame frame) {
    if (!_enters.begins(frame)) return;
    final bool open = (frame.numbers['trainRideau'] ?? 0) == 0;
    play(
      !open || random.nextDouble() >= _teeth
          ? _tunnel
          : random.nextDouble() < _proud
          ? _pleased
          : _caught,
      wait: _darkWait,
    );
  }
}
