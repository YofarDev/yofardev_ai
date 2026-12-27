import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/forest_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';

const double _dt = 1 / 30;

/// The avatar and the forest, the place first as on the stage.
class _Morning {
  _Morning(int seed, {bool calm = false})
    : forest = ForestLife(seed)..calm = calm,
      avatar = AvatarLife(seed);

  final StageLifeFrame f = StageLifeFrame()..place = StagePlace.forestCabin;
  final ForestLife forest;
  final AvatarLife avatar;

  /// What the last frame held before it was cleared.
  Set<StageLifeEvent> events = <StageLifeEvent>{};

  double get eyesX => f.numbers['gazeX']!;
  double get eyesY => f.numbers['gazeY']!;
  double get mouth => f.numbers['viseme']!;

  void step({
    Set<StageTouch> touches = const <StageTouch>{},
    StageLifeEvent? also,
  }) {
    f.touches.addAll(touches);
    f.begin(_dt);
    forest.advance(f);
    if (also != null) f.events.add(also);
    avatar.advance(f);
    events = f.events.toSet();
    f.end();
  }

  void run(double seconds) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
    }
  }

  /// Runs until the avatar asks [cue]; false when it has not within [seconds].
  bool until(LeafCue cue, double seconds) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
      if (f.leafCue == cue) return true;
    }
    return false;
  }
}

/// The first morning whose first leaf is [blown] back up, or missed.
_Morning _withLeaf({required bool blown}) {
  for (int seed = 1; seed < 40; seed++) {
    final _Morning m = _Morning(seed);
    if (!m.until(LeafCue.falls, 150)) continue;
    m.run(leafAtFace + .1);
    if ((m.f.leafCue == LeafCue.puffed) == blown) return m;
  }
  throw StateError('no such leaf');
}

void main() {
  group('the leaf', () {
    test('it reaches his face, and goes up as soon as he blows', () {
      final _Morning m = _withLeaf(blown: true);
      final (double x, double y) = m.f.leaf!;
      expect(x, closeTo(546, 20));
      expect(y, inInclusiveRange(640, 727));
      expect(m.mouth, 14);
      m.run(1);
      expect(m.f.leaf!.$2, lessThan(y - 100));
      expect(m.eyesY, lessThan(0));
      m.run(1.2);
      expect(m.mouth, 7);
      m.run(2);
      expect(m.f.leafCue, LeafCue.none);
      expect(m.f.leaf, isNull);
    });

    test('too late: it falls on, and he pouts', () {
      final _Morning m = _withLeaf(blown: false);
      final double y = m.f.leaf!.$2;
      m.run(1);
      expect(m.f.leaf!.$2, greaterThan(y + 20));
      expect(m.mouth, 1);
      m.run(2);
      expect(m.f.leafCue, LeafCue.none);
    });

    test('speech lets it fall like the others', () {
      final _Morning m = _Morning(3);
      expect(m.until(LeafCue.falls, 150), isTrue);
      m.run(2);
      m.avatar.busy = true;
      m.step();
      expect(m.f.leafCue, LeafCue.none);
      m.step();
      expect(m.f.leaf, isNull);
    });

    test('none under reduced motion', () {
      final _Morning m = _Morning(3, calm: true);
      for (int i = 0; i < 600 / _dt; i++) {
        m.step();
        expect(m.f.leaf, isNull);
        expect(m.f.leafCue, isNot(LeafCue.puffed));
      }
    });
  });

  group('the squirrel', () {
    test('it turns to him: he sometimes freezes, blink and breath too', () {
      int frozen = 0, turns = 0;
      for (int seed = 1; seed <= 60; seed++) {
        final _Morning m = _Morning(seed)..run(20);
        if (m.f.numbers['blink']! > -.9) continue;
        m.step(also: StageLifeEvent.squirrelTurns);
        turns++;
        m.run(1.2);
        final double head = m.f.numbers['lookX']!;
        final double air = m.f.numbers['avatar_souffle']!;
        bool still = true;
        for (int i = 0; i < 1.2 / _dt; i++) {
          m.step();
          still =
              still &&
              (m.f.numbers['lookX']! - head).abs() < .004 &&
              (m.f.numbers['avatar_souffle']! - air).abs() < .02 &&
              m.f.numbers['blink']! < -.8;
        }
        if (!still) continue;
        frozen++;
        expect(m.eyesX, greaterThan(.6));
        expect(m.eyesY, lessThan(-.7));
        // Then it breathes again.
        m.run(.5);
        expect(m.mouth, 14);
      }
      expect(turns, greaterThan(20));
      expect(frozen, inExclusiveRange(0, turns * .6));
    });

    test('he looks for it when it hides, and is glad to see it again', () {
      final _Morning m = _Morning(3)..run(5);
      m.step(touches: <StageTouch>{StageTouch.squirrel});
      double left = 0, right = 0, up = 0;
      for (int i = 0; i < 2.4 / _dt; i++) {
        m.step();
        if (m.eyesX < left) left = m.eyesX;
        if (m.eyesX > right) right = m.eyesX;
        if (m.eyesY < up) up = m.eyesY;
      }
      expect(left, lessThan(-.6));
      expect(right, greaterThan(.6));
      expect(up, lessThan(-.6));
      while (!m.events.contains(StageLifeEvent.squirrelReturns)) {
        m.step();
      }
      m.run(.5);
      expect(m.mouth, 13);
      expect(m.eyesY, lessThan(-.5));
    });

    test('while he speaks, it hides without him', () {
      final _Morning m = _Morning(3)..run(5);
      m.avatar.busy = true;
      m.step(touches: <StageTouch>{StageTouch.squirrel});
      m.run(.6);
      expect(m.eyesX, greaterThan(-.6));
    });
  });

  test('he listens to the birds, then finds them on the left', () {
    int heard = 0;
    for (int seed = 1; seed <= 30; seed++) {
      final _Morning m = _Morning(seed);
      while (!m.events.contains(StageLifeEvent.birds)) {
        m.step();
      }
      m.run(2.2);
      if (m.f.numbers['roll']! > -.05 || m.f.numbers['blink']! < .8) continue;
      m.run(1);
      expect(m.eyesX, lessThan(-.3));
      expect(m.f.numbers['blink'], lessThan(1));
      heard++;
    }
    expect(heard, inInclusiveRange(3, 24));
  });
}
