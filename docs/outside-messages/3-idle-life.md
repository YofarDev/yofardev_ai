# Give a silent character a life that belongs to the place he is in

You are an animation director who has designed idle behaviour for characters in games.

## The app

The app is a chat with an animated character. You type or speak; a large language model (chosen by the user: any OpenAI-compatible provider or Gemini, small models included) answers; the character says the answer aloud with an on-device voice, lip-synced, in English or French. It is a personal, open-source showcase project made with Flutter, run mostly on Android phones. It has no public users to complain or to measure.

The character is a painted young man with brown hair, glasses and a pink hoodie, in the style of retro hand-painted Japanese animation, shown from the chest up. He is in one of ten painted places: campfire at night, inside a mountain hut with snow falling outside its window, living room, train compartment, library, café, beach, forest cabin, spaceship, greenhouse. He can wear three costumes over his clothes: Batman, RoboCop, "Singularity" (a cosmic entity). Everything is 2D, in one Rive file (a vector and mesh animation format). The file has almost no logic: the app writes its numbers on every frame.

Between two messages the character is alone on screen, often for minutes. He breathes, blinks and looks around, but he looks around **a campfire, in all ten places**: on the beach he still glances at where a fire, a tent and an owl would be, and nothing that happens at the beach makes him react. We found this in the code; nobody has complained. The owner's taste is clear: few places, but very alive ones.

**Your job: design, for each place, what he looks at, what he notices and what he does alone, using only what the rig can do.** The hard constraint: no new painted drawing (a small vector shape is allowed if a sheet really needs it).

## How this exchange works

You get this one message and give one answer. There is no follow-up, so where something is missing, make an assumption and write it down.

- You have no access to the code or the files beyond what is below. Do not claim to have run or measured anything; show your calculations instead.
- Take the room you need, as long as every line can be used.
- Mark each claim [sure], [probable] or [to test]. For [to test], give the test and the result that would make us drop the idea.
- If you think this is the wrong question, say so first and why, then answer it anyway.

### How sure our facts are

[Code] read in the source on 2026-12-26. [Computed] worked out from the source, not looked at on screen. [Doubt] our own suspicion.

Start your answer with exactly this line: `Reply to message 3, facts of 2026-12-26`

**How we can check your ideas**: we can simulate an hour of idle life in a second and count what happens and how often, and we can film a few minutes. The owner judges the film by eye. Neither tells what is still pleasant after a week.

The timings and positions below are [Code].

---

# The facts

## What the rig can do

Head turn, nod and tilt; gaze; one brow number (both brows together, down or up); eyelid level (both eyes); 15 mouth shapes, numbered in the code: 0 rest, 1 pressed lips, 7 a small teeth-together opening, 10 wide open, 13 round "oh", 14 small round "oo"; breath depth; wind in the hair and hoodie cords; one drawn arm pose, a wave of 2.1 s (one arm, in any place; the app uses it for greetings, so use it rarely). **Nothing else**: no other arm or hand pose, no object in his hands, no turning or leaning of the body, no walking.

Looks are given as (x, y) from -1 to 1: x to his left or right as seen on screen (positive is the right side of the screen), y positive downwards. (0, 0) is the user. A value of 1 turns the head by about 20° or nods it by about 12°; the code below keeps ordinary idle looks well inside that and only touches go further.

## The picture

Each place is a picture of 832 × 1248 units, with him in the middle: his head is centred near x 422, y 668. Positions below are (left, top, right, bottom). The existing code uses hand-picked looks: a lamp at (608, 515, 765, 815) is looked at with (.75, .05), a bulb at (560, 170, 745, 430) with (.6, -.6). As a starting rule for others, take x = (X − 422) / 360 and y = (Y − 668) / 610 from the centre of the target [Computed from those two].

## The places

| Place | What can be touched | What moves by itself |
| --- | --- | --- |
| Campfire | fire (lower right, around x 656, y 934), owl (upper right) | fire crackles every 6–15 s; owl hoots every 25–60 s, glances every 8–17 s; fireflies; tent on the left |
| Mountain hut (he is indoors, the window is behind him) | nothing | snow outside; a far chalet whose window goes dark and lights again; chimney smoke |
| Living room | lamp (left), cat (right) | the cat's tail (3–8 s), ear (4–11 s), naps; a city window lights up (6–16 s); a moth at the lamp |
| Train | curtains: left (100, 120, 225, 755), right (590, 120, 715, 755) | landscape; a tunnel of about 10 s, first 50–110 s after boarding, then every 150–330 s; birds flying alongside |
| Library | clock (113, 268, 300, 830), lamp (608, 515, 765, 815), storm window (300, 70, 530, 520) | lightning every 13–30 s, thunder .7–1.9 s later; pendulum; the clock shows the real time; a mouse behind the books |
| Café | espresso machine (600, 470, 832, 840), window (273, 137, 551, 530) | a passer-by outside every 22–55 s, for 9 s; the window fogs over 45 s; a cat asleep; a neighbour's window. A served coffee takes about 5 s and is cold after 45 s |
| Beach | gull (625, 720, 725, 840), sea (0, 690, 832, 900) | a wave every 7.5 s; a big wave every 25–60 s; the gull looks around (2.5–7 s), flies off for 7–14 s when touched; a far flock (30–75 s); a sailing boat |
| Forest cabin | squirrel (520, 58, 654, 190), branch (230, 30, 560, 310) | a falling leaf (4–10 s); birds (25–60 s, for 15 s); the squirrel turns (7–18 s), hides for 8–16 s when touched |
| Spaceship | hanging lamp (150, 120, 225, 350), porthole with a planet (226, 130, 645, 530) | a meteor (14–36 s); a shuttle (50–120 s, for 17 s); radio chatter (35–80 s); silent storms and an aurora on the planet |
| Greenhouse | bulb (560, 170, 745, 430), plant (127, 535, 260, 710), basin (615, 760, 832, 900) | a drop falls into the basin (9–20 s); a butterfly every 25–65 s: flies in for 6.5 s, rests 5.5 s at (590, 204), flies out for 5 s; mist; a moth |

The app knows the exact moment of most of these. Exceptions: fireflies, the far chalet, the moths, the mouse, the café's cat and the neighbour's window, the far flock, the sailing boat, and the planet's storms and aurora run on fixed loops inside the Rive file, so the app cannot react to them.

Today he reacts to only two events: the fire's crackle and the owl's hoot. Touches make him look at the fire, the owl, a lamp, the cat or a curtain, nothing else.

The sounds are quiet and follow what is drawn. The tunnel must stay rare and automatic (the owner's decision); he may react to it.

## What he does today

The whole idle life, the same in every place:

```dart
import 'dart:math' as math;

import 'stage_life_frame.dart';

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
// Reactions.
const double _crackChance = .35, _crackRest = 8;
const double _gestureMin = 20, _gestureMax = 45, _yawnRest = 100;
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
    _cx = x;
    _cy = y;
    _share = share ?? _between(.65, .9);
    _lead = _eyeLead;
    _hold = duration;
    _tilt = _random.nextDouble() < _tiltChance
        ? _between(.05, .13) * (_random.nextBool() ? 1 : -1)
        : _tilt * .25;
    // A big change of look often comes with a blink.
    if (jump > .24 &&
        _sinceBlink > _blinkSpacing &&
        _random.nextDouble() < _blinkOnShift) {
      _startBlink();
    }
  }

  void _nextSpot() {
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

  void _reactions(StageLifeFrame frame, double dt) {
    _sinceCrack += dt;
    if (frame.events.contains(StageLifeEvent.owlHoot)) {
      _owlWait = _between(.3, .6);
    }
    if (frame.events.contains(StageLifeEvent.fireCrack) &&
        _sinceCrack > _crackRest &&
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

    final double tx, ty, roll, gx, gy, stiffness;
    if (priority) {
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
      roll = _tilt + _tx * .12;
      stiffness = _restStiffness;
      gx = ((_cx - _headX.x) + _cx + _saccadeX).clamp(-.85, .85).toDouble();
      gy = ((_cy - _headY.x) + _cy + _saccadeY).clamp(-.85, .85).toDouble();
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
    _nextMimic -= dt;
    if (_nextMimic <= 0 && !_priority) {
      _nextMimic = _between(_gestureMin, _gestureMax);
      final double draw = _random.nextDouble();
      // The yawn and the exhale wait for the next breath in, which will be big.
      if (draw < .3 && _sinceYawn > _yawnRest) {
        _mimicAtSigh = _Mimic.yawn;
        _sinceYawn = 0;
      } else if (draw < .52) {
        _mimicAtSigh = _Mimic.exhale;
      } else {
        _play(draw < .76 ? _Mimic.brows : _Mimic.pout);
      }
    }
    if (_priority || _mimicAge >= _mimic.duration) _mimic = _Mimic.none;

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
    _brows = glide(_brows, brows, 10, dt);
    frame.numbers['viseme'] = mouth.toDouble();
    frame.numbers['brow'] = _brows;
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
    if (_nextBlink <= 0) _startBlink();

    _nextHeaviness -= dt;
    _heavyFor -= dt;
    if (_nextHeaviness <= 0) {
      _nextHeaviness = _between(35, 80);
      _heavyFor = _between(4, 8);
    }
    _heavy = glide(
      _heavy,
      _heavyFor > 0 && !_priority ? _heavyLid : 0,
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
    _closed = glide(
      _closed,
      yawning ? .95 : math.max(_heavy, _squinting),
      11,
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
      _nextSigh = _between(_sighMin, _sighMax);
      _cycle = _sighDuration;
      _depth = _sighDepth;
    } else {
      _cycle = _between(_cycleMin, _cycleMax);
      _depth = _between(_depthMin, _depthMax);
    }
  }

  void _breathe(StageLifeFrame frame, double dt) {
    _nextSigh -= dt;
    _phase += dt / _cycle;
    if (_phase >= 1) _newCycle();
    // In (40 %), out (50 %), a small pause.
    final double p = _phase;
    final double shape = p < .4
        ? .5 - .5 * math.cos(math.pi * p / .4)
        : p < .9
        ? .5 + .5 * math.cos(math.pi * (p - .4) / .5)
        : 0;
    // Softens a cycle cut by a sigh.
    _air = glide(_air, _depth * shape, 9, dt);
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
```

`frame.dt` is the time since the last frame in seconds; `frame.numbers` go to the drawing; `glow` is the fire's brightness, always 1 away from the campfire; `wind` goes from 0 to 1 and blows in every place. `fingerX` and `fingerY` are the look asked by the user's finger; `touches` holds what was just touched; `events` holds what just happened in the place; `lampLook` is where the lamp of the place is. In the code, `share` is how much of a look the head carries, the eyes doing the rest; in your sheets, "share of the time" is something else. `glide` moves a value towards a target at a given speed.

Around it:

- When he speaks, or during a gesture, speech drives the head and only 15 % of the idle head movement remains.
- After 30 s without any activity from the user, a second system also makes him glance away for 1.2 s every 6 to 10 s. It stops when the user touches the screen or sends a message. Its later stages (2 min, 10 min) existed for an older drawing and show nothing now, so you may define your own.
- A mood (happy, sad, angry…) may add an offset to the brows.
- With "reduced motion" on, idle head movement is cut to 30 % and there is no wind.
- **Costumes** have habits: RoboCop's head moves in steps and never tilts; Batman's cape moves by itself; Singularity has a surge of light every 7 to 14 s, drawn on him and not known to the code above.

## Already refused

- Making the place shift with his head: tried, the owner found it strange.
- Props in his hands: an older version had them; they are not drawn any more.
- More places: two were removed to make the others better.
- Catching or following a snowflake, or shivering in a gust, at the hut: he is indoors.
- Small looks with the eyes alone: at .6 the pupil moves 1.6 px on a phone 390 px wide, so they need some head or a wider gaze.
- Longer looks while the cat sleeps: its naps last 1 to 3 s.

## What we already doubt

Do not just repeat these; go further or go elsewhere.

- Each place needs its own list of things to look at.
- Lightning, the tunnel and a big wave should make him react.
- He returns to the user's eyes 76 % of the time, which may feel like staring after a few minutes.
- Purely random timers may be what makes idle life look mechanical.

## What it costs us

- **Free**: changing a number or a rule in the app's code.
- **Cheap**: a new number in the Rive file that moves, rotates or bends something already drawn, or a new simple vector shape (the file is generated by a script).
- **Expensive**: any new painted drawing. Each needs image generation and the owner's approval by eye.
- **Out of the question**: 3D, redrawing the character, a second character, video.

Telling the app about an event it does not know (the mouse, the sailing boat) is cheap.

---

# What we want from you

1. **The principle** (ten lines at most): what makes idle life believable for minutes with a head, eyes, brows and breath only, and what in the current code works against it.
2. **One sheet per place**, all ten, each with:
   - 3 to 5 things to look at: name, look (x, y), share of the time, how long;
   - 1 to 3 reactions to events of that place: event, chance, delay, exact movement as a short timeline (time, head, gaze, brow, lids, mouth, breath), rest time before it can happen again;
   - one habit he has only there, seen about once every 2 to 5 minutes, that the owner would want to show to someone.
3. **The shared engine**: the rules that choose between looking, reacting, habits and returning to the user, in at most 40 lines of pseudocode. Say how it avoids repetition and what happens when two events come together.
4. **A quiet arc**: how he changes between 0 and 10 minutes of silence, and what brings him back.
5. **Costumes**: one change per costume to all this, no more.
6. **What to remove** from the current code.
7. **A budget table**: for each place, expected looks, reactions and habits per minute under your rules, with the calculation, so that we can compare it with a simulation.
8. **The order of checks**: which place to try first, and what in its film would make us drop the approach.

Each sheet must work with the shared engine but not depend on another sheet, so that we can keep some and leave others.

# What would make the answer useless

- Actions the rig cannot do (sipping, reading, waving at the gull with the other hand, shrugging).
- The same behaviour in ten places with other nouns.
- Constant activity: he must also be able to do nothing.
- Descriptions of a mood in place of numbers and times.
