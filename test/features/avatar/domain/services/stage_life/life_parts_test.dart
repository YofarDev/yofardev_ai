import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/fire_frames.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/fire_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/living_room_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/owl_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/train_life.dart';

const double _dt = 1 / 60;
const int _fiveMinutes = 5 * 60 * 60;

/// The train's landscape, from the farthest strip to the nearest.
const List<String> _strips = <String>[
  'trainCiel',
  'trainNuages',
  'trainCote',
  'trainViaduc',
  'trainRive',
  'trainPoteaux',
];

/// Runs [part] for [frames] frames, calling [check] after each.
StageLifeFrame _run(
  StageLifePart part, {
  StageLifeFrame? frame,
  int frames = _fiveMinutes,
  void Function(StageLifeFrame frame)? check,
}) {
  final StageLifeFrame f = frame ?? StageLifeFrame();
  for (int i = 0; i < frames; i++) {
    f.begin(_dt);
    part.advance(f);
    check?.call(f);
    f.end();
  }
  return f;
}

/// The first key out of its range, or null.
String? _outOfRange(StageLifeFrame f, Map<String, (double, double)> ranges) {
  for (final MapEntry<String, (double, double)> e in ranges.entries) {
    final double v = f.numbers[e.key]!;
    if (!(v >= e.value.$1 && v <= e.value.$2)) return '${e.key} = $v';
  }
  return null;
}

void main() {
  test('the fire stays in range for five minutes', () {
    final Map<String, (double, double)> ranges = <String, (double, double)>{
      'feu_image': (0, fireLoopFrames + fireFlareFrames - 1.0),
      'fire': (0, 1),
      'feu_sol': (0, 1),
      'rimA': (0, 1),
      'feuX': (-1, 1),
      'feuY': (-1, 1),
      'feu_sx': (.5, 1.8),
      'feu_sy': (.5, 1.8),
      for (int i = 0; i < 16; i++) 'feu_e${i}o': (0, 1),
    };
    String? bad;
    _run(
      FireLife(3),
      check: (StageLifeFrame f) => bad ??= _outOfRange(f, ranges),
    );
    expect(bad, isNull);
  });

  test('the owl stays in range for five minutes and hoots', () {
    final Map<String, (double, double)> ranges = <String, (double, double)>{
      'hibou_x': (-12, 12),
      'hibou_y': (-12, 12),
      'hibou_rot': (-.3, .3),
      'hibou_sx': (.85, 1.2),
      'hibou_sy': (.85, 1.2),
      for (int i = 1; i <= 5; i++) 'hibou_t$i': (0, 1),
    };
    String? bad;
    int hoots = 0;
    _run(
      OwlLife(3),
      check: (StageLifeFrame f) {
        bad ??= _outOfRange(f, ranges);
        hoots += f.sounds.where((StageSound s) => s == StageSound.owl).length;
      },
    );
    expect(bad, isNull);
    expect(hoots, greaterThan(2));
  });

  test('the living room stays in range for five minutes', () {
    final Map<String, (double, double)> ranges = <String, (double, double)>{
      'salonLampe': (0, 1),
      'salonHalo': (0, 1),
      'salonChatSouffle': (0, 1),
      'salonChatTete': (0, 1),
      'salonChatYeux': (0, 1),
      'salonChatClos': (0, 1),
      'salonChatOreille': (0, 1),
      for (int i = 0; i < 3; i++) 'salonQueue$i': (-1.5, 1.5),
      for (int i = 0; i < 6; i++) 'salonFen$i': (0, 1),
    };
    for (final bool calm in <bool>[false, true]) {
      String? bad;
      int frames = 0, purrs = 0;
      _run(
        LivingRoomLife(3)..calm = calm,
        check: (StageLifeFrame f) {
          bad ??= _outOfRange(f, ranges);
          purrs += f.sounds.length;
          if (++frames % 600 == 0) f.touches.add(StageTouch.cat);
        },
      );
      expect(bad, isNull, reason: 'calm: $calm');
      expect(purrs, 0, reason: 'touches are dropped at the end of a frame');
    }
  });

  test('a touch on the lamp puts it out, another one lights it again', () {
    final LivingRoomLife room = LivingRoomLife(3);
    final StageLifeFrame f = _run(room, frames: 30);
    final int warm = room.lit;
    final List<StageSound> sounds = <StageSound>[];
    void press() {
      f.touches.add(StageTouch.lamp);
      f.dt = _dt;
      room.advance(f);
      sounds.addAll(f.sounds);
      f.end();
      _run(room, frame: f, frames: 180);
    }

    press();
    expect(room.lampOn, isFalse);
    expect(f.numbers['salonLampe'], 0);
    expect(f.numbers['salonHalo'], 0);
    expect(room.lit, isNot(warm));
    press();
    expect(room.lampOn, isTrue);
    expect(f.numbers['salonLampe'], 1);
    expect(sounds, <StageSound>[StageSound.lamp, StageSound.lamp]);
  });

  test('a stroked cat lifts its head and purrs once per answer', () {
    final LivingRoomLife room = LivingRoomLife(3);
    final StageLifeFrame f = _run(room, frames: 30);
    int purrs = 0;
    double head = 0;
    void stroke() {
      f.touches.add(StageTouch.cat);
      f.dt = _dt;
      room.advance(f);
      purrs += f.sounds.length;
      f.end();
    }

    stroke();
    _run(
      room,
      frame: f,
      frames: 60,
      check: (StageLifeFrame frame) => head = frame.numbers['salonChatTete']!,
    );
    expect(head, greaterThan(.9));
    stroke();
    expect(purrs, 1);
    _run(room, frame: f, frames: 600);
    expect(f.numbers['salonChatTete'], lessThan(.01));
    stroke();
    expect(purrs, 2);
  });

  test('the train stays in range for five minutes', () {
    final Map<String, (double, double)> ranges = <String, (double, double)>{
      for (final String strip in _strips) strip: (0, 1),
      'trainRideau': (0, 4),
      'trainJour': (0, 1),
      'trainTunnel': (0, 1),
      'trainNoir': (0, 1),
      'trainSecousse': (0, 1),
    };
    for (final bool calm in <bool>[false, true]) {
      String? bad;
      int frames = 0;
      _run(
        TrainLife(3)..calm = calm,
        check: (StageLifeFrame f) {
          bad ??= _outOfRange(f, ranges);
          if (++frames % 600 == 0) f.touches.add(StageTouch.curtain);
        },
      );
      expect(bad, isNull, reason: 'calm: $calm');
    }
  });

  test('the landscape: the nearer the faster, and it loops', () {
    // px each strip goes by in a second, its length from the drawing
    const Map<String, double> lengths = <String, double>{
      'trainCiel': 462,
      'trainNuages': 846,
      'trainCote': 1382,
      'trainViaduc': 1230,
      'trainRive': 2196,
      'trainPoteaux': 900,
    };
    double speed(String strip, {required bool calm}) {
      final TrainLife train = TrainLife(3)..calm = calm;
      final StageLifeFrame f = _run(train, frames: 1);
      final double from = f.numbers[strip]!;
      final double to = _run(train, frame: f, frames: 60).numbers[strip]!;
      return (to - from) % 1 * lengths[strip]!;
    }

    double last = 0;
    for (final String strip in _strips) {
      final double now = speed(strip, calm: false);
      expect(now, greaterThan(last), reason: strip);
      expect(speed(strip, calm: true), closeTo(now * .08, .01));
      last = now;
    }
  });

  test('a touch closes the curtains drawing by drawing, another one opens '
      'them', () {
    final TrainLife train = TrainLife(3);
    final StageLifeFrame f = _run(train, frames: 30);
    final int day = train.lit;
    expect(f.numbers['trainRideau'], 0);
    final List<StageSound> sounds = <StageSound>[];
    List<double> pull() {
      final List<double> seen = <double>[];
      f.touches.add(StageTouch.curtain);
      f.dt = _dt;
      train.advance(f);
      sounds.addAll(f.sounds);
      f.end();
      _run(
        train,
        frame: f,
        frames: 120,
        check: (StageLifeFrame f) {
          final double now = f.numbers['trainRideau']!;
          if (seen.isEmpty || seen.last != now) seen.add(now);
        },
      );
      return seen;
    }

    expect(pull(), <double>[0, 1, 2, 3, 4]);
    expect(train.curtainOpen, isFalse);
    expect(f.numbers['trainJour'], lessThan(.01));
    expect(train.lit, isNot(day));
    expect(pull(), <double>[4, 3, 2, 1, 0]);
    expect(train.curtainOpen, isTrue);
    expect(f.numbers['trainJour'], greaterThan(.8));
    expect(sounds, <StageSound>[StageSound.curtain, StageSound.curtain]);
  });

  test('the tunnel is rare, comes by itself and passes in ten seconds', () {
    for (int seed = 0; seed < 5; seed++) {
      final TrainLife train = TrainLife(seed);
      final List<double> starts = <double>[], ends = <double>[];
      bool before = false;
      _run(
        train,
        frames: 3 * _fiveMinutes,
        check: (StageLifeFrame f) {
          final bool now = f.numbers['trainTunnel']! > 0;
          if (now != before) (now ? starts : ends).add(f.t);
          before = now;
        },
      );
      expect(starts.first, inInclusiveRange(50, 111), reason: 'seed $seed');
      expect(starts.length, inInclusiveRange(3, 6), reason: 'seed $seed');
      for (int i = 0; i < ends.length; i++) {
        expect(ends[i] - starts[i], closeTo(9.9, .1));
        if (i > 0) expect(starts[i] - ends[i - 1], inInclusiveRange(150, 331));
      }
    }
  });

  test('the tunnel darkens without a flash, then the day comes back', () {
    final TrainLife train = TrainLife(3);
    final StageLifeFrame f = _run(train, frames: 30);
    final int day = train.lit;
    train.startTunnel();
    double last = 0, step = 0, dark = 0;
    int night = day, inside = 0;
    _run(
      train,
      frame: f,
      frames: 15 * 60,
      check: (StageLifeFrame f) {
        final double now = f.numbers['trainNoir']!;
        if ((now - last).abs() > step) step = (now - last).abs();
        if (now > dark) (dark, night) = (now, train.lit);
        if (train.inTunnel) inside++;
        last = now;
      },
    );
    expect(dark, greaterThan(.95));
    // half a second at least from day to dark
    expect(step, lessThan(1 / 30));
    expect(inside / 60, closeTo(7, .1));
    expect(night & 0xFF, lessThan((day & 0xFF) * .7));
    expect(train.inTunnel, isFalse);
    expect(f.numbers['trainNoir'], lessThan(.01));
    expect(f.numbers['trainTunnel'], 0);
    expect(f.numbers['trainJour'], greaterThan(.8));
  });

  test('reduced motion: no tunnel, nothing shakes; one under way stops', () {
    final TrainLife train = TrainLife(3)..startTunnel();
    final StageLifeFrame f = _run(train, frames: 180);
    expect(train.inTunnel, isTrue);
    train.calm = true;
    _run(
      train,
      frame: f,
      check: (StageLifeFrame f) {
        expect(f.numbers['trainTunnel'], 0);
        expect(f.numbers['trainSecousse'], 0);
      },
    );
    expect(f.numbers['trainNoir'], 0);
  });

  test('the avatar stays in range for five minutes', () {
    final Map<String, (double, double)> ranges = <String, (double, double)>{
      'lookX': (-1, 1),
      'lookY': (-1, 1),
      'roll': (-1, 1),
      'gazeX': (-1, 1),
      'gazeY': (-1, 1),
      'blink': (-1, 1),
      'brow': (-1, 1),
      'viseme': (0, 14),
      'avatar_souffle': (0, 2.2),
      for (int i = 0; i < 5; i++) 'avatar_meche$i': (-1, 2),
      for (int i = 0; i < 2; i++) 'avatar_cordon$i': (-1, 2),
    };
    String? bad;
    _run(
      AvatarLife(3),
      check: (StageLifeFrame f) => bad ??= _outOfRange(f, ranges),
    );
    expect(bad, isNull);
  });

  test('a touch on the fire flares it and stirs the embers in turn', () {
    final FireLife fire = FireLife(3);
    final StageLifeFrame f = _run(fire, frames: 60);
    final List<String> triggers = <String>[];
    final List<StageSound> sounds = <StageSound>[];
    double drawing = 0;
    for (int touch = 0; touch < 2; touch++) {
      f.touches.add(StageTouch.fire);
      _run(
        fire,
        frame: f,
        frames: 70,
        check: (StageLifeFrame frame) {
          triggers.addAll(frame.triggers);
          sounds.addAll(frame.sounds);
          final double image = frame.numbers['feu_image']!;
          if (image > drawing) drawing = image;
        },
      );
    }
    expect(triggers, <String>['braisesA', 'braisesB']);
    expect(sounds, <StageSound>[StageSound.embers0, StageSound.embers1]);
    expect(drawing, greaterThanOrEqualTo(fireLoopFrames));
  });

  test('a touch on the owl turns its head and it hoots at some point', () {
    final OwlLife owl = OwlLife(3);
    final StageLifeFrame f = _run(owl, frames: 30);
    f.touches.add(StageTouch.owl);
    bool turned = false, hooted = false;
    _run(
      owl,
      frame: f,
      frames: 60,
      check: (StageLifeFrame frame) {
        turned |= frame.events.contains(StageLifeEvent.owlTurn);
      },
    );
    _run(
      owl,
      frame: f,
      check: (StageLifeFrame frame) {
        hooted |= frame.events.contains(StageLifeEvent.owlHoot);
      },
    );
    expect(turned, isTrue);
    expect(hooted, isTrue);
  });
}
