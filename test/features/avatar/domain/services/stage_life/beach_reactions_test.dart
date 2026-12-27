import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/beach_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/staring_contest.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/wave_reaction.dart';

const double _dt = 1 / 30;

/// The avatar and the sea, the place first as on the stage.
class _Afternoon {
  _Afternoon(int seed, {bool calm = false})
    : beach = BeachLife(seed)..calm = calm,
      avatar = AvatarLife(seed);

  final StageLifeFrame f = StageLifeFrame()..place = StagePlace.beach;
  final BeachLife beach;
  final AvatarLife avatar;

  /// What the last frame held before it was cleared.
  bool bigWave = false;
  List<StageSound> sounds = <StageSound>[];

  void step({Set<StageTouch> touches = const <StageTouch>{}}) {
    f.touches.addAll(touches);
    f.begin(_dt);
    beach.advance(f);
    avatar.advance(f);
    bigWave = f.events.contains(StageLifeEvent.bigWave);
    sounds = f.sounds.toList();
    f.end();
  }

  void run(double seconds) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
    }
  }

  /// Seconds until the gull is told [cue], or null within [seconds].
  double? until(GullCue cue, double seconds) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
      if (f.gull == cue) return i * _dt;
    }
    return null;
  }
}

/// The first afternoon whose first contest ends with [cue].
_Afternoon _endingWith(GullCue cue, {bool calm = false}) {
  for (int seed = 1; seed < 40; seed++) {
    final _Afternoon a = _Afternoon(seed, calm: calm);
    if (a.until(GullCue.held, 150) == null) continue;
    while (a.f.gull == GullCue.held) {
      a.step();
    }
    if (a.f.gull == cue) return a;
  }
  throw StateError('no contest ends with $cue');
}

void main() {
  group('staring contest', () {
    test('he wins: the gull yields once, then he looks at the user', () {
      final StaringContest contest = StaringContest()..start(wins: true);
      final List<GullCue> cues = <GullCue>[];
      for (int i = 0; i < 4.8 / _dt; i++) {
        cues.add(contest.step(_dt));
        expect(contest.staring, isTrue);
        expect(contest.pose!.lid, lessThan(.6));
      }
      expect(contest.pose!.brow, lessThan(-.7));
      for (int i = 0; i < 3 / _dt; i++) {
        cues.add(contest.step(_dt));
      }
      expect(contest.pose!.headX, 0);
      expect(contest.pose!.brow, greaterThan(0));
      for (int i = 0; i < 2 / _dt; i++) {
        cues.add(contest.step(_dt));
      }
      expect(contest.pose, isNull);
      expect(cues.where((GullCue c) => c == GullCue.yields), hasLength(1));
      expect(cues, isNot(contains(GullCue.wins)));
    });

    test('he loses: he blinks first, then looks away whistling', () {
      final StaringContest contest = StaringContest()..start(wins: false);
      final List<GullCue> cues = <GullCue>[];
      void run(double seconds) {
        for (int i = 0; i < seconds / _dt; i++) {
          cues.add(contest.step(_dt));
        }
      }

      run(4.6);
      expect(contest.staring, isFalse);
      expect(contest.pose!.lid, 1);
      expect(cues, everyElement(GullCue.held));
      run(1);
      expect(contest.pose!.headX, lessThan(0));
      expect(contest.pose!.mouth, 14);
      run(3);
      expect(contest.pose, isNull);
      expect(cues.where((GullCue c) => c == GullCue.wins), hasLength(1));
      expect(cues, isNot(contains(GullCue.yields)));
    });

    test('the first comes after about a minute, without a blink', () {
      for (int seed = 1; seed <= 8; seed++) {
        final _Afternoon a = _Afternoon(seed);
        // The gull may be away, or a look may have to end first.
        expect(a.until(GullCue.held, 150), greaterThan(44));
        // Until the moment he loses, when he does.
        a.run(.5);
        for (int i = 0; i < 3.7 / _dt; i++) {
          expect(a.f.gull, GullCue.held);
          expect(a.f.numbers['blink'], lessThan(.5), reason: 'seed $seed');
          a.step();
        }
      }
    });

    test('the gull that yields flies off, and he follows it', () {
      final _Afternoon a = _endingWith(GullCue.yields)..step();
      expect(a.sounds, contains(StageSound.flap));
      double right = 0, left = 0;
      bool flew = false;
      for (int i = 0; i < 3.2 / _dt; i++) {
        a.step();
        flew |= a.f.numbers['plageVol'] == 1;
        final double eyes = a.f.numbers['gazeX']!;
        if (eyes > right) right = eyes;
        if (eyes < left) left = eyes;
      }
      expect(flew, isTrue);
      expect(right, greaterThan(.3));
      expect(left, lessThan(-.2));
    });

    test('the gull that wins calls and stays', () {
      final _Afternoon a = _endingWith(GullCue.wins)..step();
      expect(a.sounds, contains(StageSound.gull));
      a.run(2);
      expect(a.f.numbers['plageMouette'], 1);
    });

    test('reduced motion: the gull that yields stays on its post', () {
      final _Afternoon a = _endingWith(GullCue.yields, calm: true);
      for (int i = 0; i < 4 / _dt; i++) {
        a.step();
        expect(a.f.numbers['plageMouette'], 1);
      }
    });

    test('a finger or speech interrupts it, a mood prevents it', () {
      final _Afternoon finger = _Afternoon(1)..until(GullCue.held, 150);
      finger.f.fingerX = -.5;
      finger
        ..step()
        ..step();
      expect(finger.f.gull, GullCue.none);

      final _Afternoon speech = _Afternoon(1)..until(GullCue.held, 150);
      speech.avatar.busy = true;
      speech.step();
      expect(speech.f.gull, GullCue.none);

      final _Afternoon mood = _Afternoon(1);
      mood.avatar.moody = true;
      expect(mood.until(GullCue.held, 240), isNull);
    });

    test('touching the gull ends it, and so does leaving', () {
      final _Afternoon touched = _Afternoon(1)..until(GullCue.held, 150);
      touched.step(touches: <StageTouch>{StageTouch.seagull});
      touched.run(.5);
      expect(touched.f.gull, GullCue.none);

      final _Afternoon left = _Afternoon(1)..until(GullCue.held, 150);
      left.f.place = StagePlace.campfire;
      left.step();
      expect(left.f.gull, GullCue.none);
    });
  });

  group('waves', () {
    test('a big one: he turns, says "oh", then squints', () {
      final WaveReaction wave = WaveReaction()..start();
      void run(double seconds) {
        for (int i = 0; i < seconds / _dt; i++) {
          wave.step(_dt);
        }
      }

      run(.5);
      expect(wave.pose!.eyesX, greaterThan(.5));
      expect(wave.pose!.mouth, 0);
      run(1.3);
      expect(wave.pose!.mouth, 14);
      run(1);
      expect(wave.pose!.lid, .5);
      run(2);
      expect(wave.pose, isNull);
    });

    /// How many big waves come, and how many get an "oh", in ten minutes.
    (int, int) count({bool busy = false, bool calm = false}) {
      final _Afternoon a = _Afternoon(5, calm: calm)..avatar.busy = busy;
      int waves = 0, ohs = 0, since = 1000;
      bool open = false;
      for (int i = 0; i < 600 / _dt; i++) {
        a.step();
        since++;
        if (a.bigWave) {
          waves++;
          since = 0;
        }
        final bool oh = a.f.numbers['viseme'] == 14 && since < 2.5 / _dt;
        if (oh && !open) ohs++;
        open = oh;
      }
      return (waves, ohs);
    }

    test('some of them, not all; none while it speaks', () {
      final (int waves, int ohs) = count();
      expect(waves, greaterThan(8));
      expect(ohs, inInclusiveRange(3, waves - 1));
      expect(count(busy: true).$2, 0);
    });

    test('reduced motion has no big wave', () {
      expect(count(calm: true).$1, 0);
    });

    test('he breathes in as the wave comes up, out as it goes back', () {
      final _Afternoon a = _Afternoon(2)..run(10);
      double high = 0, low = 1;
      for (int i = 0; i < 20 / _dt; i++) {
        a.step();
        final double air = a.f.numbers['avatar_souffle']!;
        if (a.f.tide > .6) high = air > high ? air : high;
        if (a.f.tide < .05) low = air < low ? air : low;
      }
      expect(high, greaterThan(.6));
      expect(low, lessThan(.1));
    });
  });
}
