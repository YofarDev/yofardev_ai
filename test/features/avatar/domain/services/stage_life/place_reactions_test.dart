import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/cafe_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/greenhouse_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/hut_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/ship_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/train_life.dart';

const double _dt = 1 / 30;

/// The avatar in one place, the place first as on the stage.
class _Visit {
  _Visit(StagePlace place, int seed, {bool calm = false})
    : life = switch (place) {
        StagePlace.cafe => CafeLife(seed),
        StagePlace.trainCompartment => TrainLife(seed),
        StagePlace.mountainHut => HutLife(seed),
        StagePlace.deepSpace => ShipLife(seed),
        _ => GreenhouseLife(seed),
      },
      avatar = AvatarLife(seed)..calm = calm {
    f.place = place;
    if (life case final CafeLife it) it.calm = calm;
    if (life case final TrainLife it) it.calm = calm;
    if (life case final HutLife it) it.calm = calm;
    if (life case final ShipLife it) it.calm = calm;
    if (life case final GreenhouseLife it) it.calm = calm;
  }

  final StageLifeFrame f = StageLifeFrame();
  final StageLifePart life;
  final AvatarLife avatar;

  double get headX => f.numbers['lookX']!;
  double get headY => f.numbers['lookY']!;
  double get eyesX => f.numbers['gazeX']!;
  double get brow => f.numbers['brow']!;
  double get lids => f.numbers['blink']!;
  double get mouth => f.numbers['viseme']!;
  double number(String name) => f.numbers[name] ?? 0;

  void step([StageTouch? touch]) {
    if (touch != null) f.touches.add(touch);
    f.begin(_dt);
    life.advance(f);
    avatar.advance(f);
    f.end();
  }

  void run(double seconds, [void Function()? each]) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
      each?.call();
    }
  }

  /// Runs until [test]; false when it is not true within [seconds].
  bool until(bool Function() test, double seconds) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
      if (test()) return true;
    }
    return false;
  }
}

/// The first visit to [place] where [shows] comes true within [seconds].
_Visit _find(
  StagePlace place,
  bool Function(_Visit visit) shows, {
  double seconds = 240,
}) {
  for (int seed = 1; seed < 40; seed++) {
    final _Visit visit = _Visit(place, seed);
    if (visit.until(() => shows(visit), seconds)) return visit;
  }
  throw StateError('it never happens');
}

void main() {
  group('the café', () {
    test('it waits for its coffee, smells it and blows on it', () {
      final _Visit v = _Visit(StagePlace.cafe, 3)..step(StageTouch.espresso);
      v.run(2);
      expect(v.headX, greaterThan(.2));
      v.run(5.2);
      expect(v.lids, greaterThan(.9));
      expect(v.until(() => v.mouth == 14, 2), isTrue);
      expect(v.until(() => v.mouth == 7 && v.eyesX.abs() < .2, 3), isTrue);
    });

    test('nobody drank it: it is sorry', () {
      final _Visit v = _Visit(StagePlace.cafe, 3)..step(StageTouch.espresso);
      expect(v.until(() => v.number('cafeFumet') > .5, 20), isTrue);
      expect(v.until(() => v.number('cafeFumet') <= .001, 60), isTrue);
      expect(v.until(() => v.brow < -.2, 3), isTrue);
    });

    test('its eyes follow somebody in the street', () {
      final _Visit v = _find(
        StagePlace.cafe,
        (_Visit v) => v.number('cafePassant') > .3 && v.brow > .1,
      );
      final double before = v.eyesX;
      v.run(3);
      expect(v.eyesX, greaterThan(before + .1));
    });

    test('it greets one it knows with its chin and its brows', () {
      final _Visit v = _find(
        StagePlace.cafe,
        (_Visit v) => v.number('cafePassant') > 0 && v.brow > .7,
      );
      expect(v.headY, lessThan(-.1));
    });

    test('speech stops everything', () {
      final _Visit v = _Visit(StagePlace.cafe, 3)..step(StageTouch.espresso);
      v.run(6.5);
      v.avatar.busy = true;
      v.run(3, () => expect(v.mouth, 0));
      v.avatar.busy = false;
      // It does not pick up where it was.
      v.run(2, () => expect(v.mouth, 0));
    });
  });

  group('the train', () {
    _Visit inTunnel(int seed) {
      final _Visit v = _Visit(StagePlace.trainCompartment, seed)..run(5);
      (v.life as TrainLife).startTunnel();
      return v;
    }

    test('its ears pop in the tunnel', () {
      final _Visit v = inTunnel(4);
      expect(v.until(() => v.mouth == 1, 4), isTrue);
      expect(v.until(() => v.mouth == 13, 2), isTrue);
    });

    test('it looks at its teeth in the dark window, most of the time', () {
      int teeth = 0;
      for (int seed = 1; seed <= 40; seed++) {
        final _Visit v = inTunnel(seed);
        if (v.until(() => v.mouth == 7, 9)) {
          teeth++;
          expect(v.headX, greaterThan(.14));
          expect(v.number('trainNoir'), greaterThan(.8));
        }
      }
      expect(teeth, inInclusiveRange(20, 36));
    });

    test('not in drawn curtains', () {
      for (int seed = 1; seed <= 10; seed++) {
        final _Visit v = _Visit(StagePlace.trainCompartment, seed)
          ..step(StageTouch.curtain)
          ..run(5);
        (v.life as TrainLife).startTunnel();
        v.run(9, () => expect(v.mouth, isNot(7)));
      }
    });

    test('its eyes go with the landscape, then jump back', () {
      int jumps = 0, back = 0;
      final _Visit v = _Visit(StagePlace.trainCompartment, 5);
      double before = 0;
      v.run(45, () {
        final double gone = v.eyesX - before;
        before = v.eyesX;
        if (gone < 0) back++;
        if (gone > .03) jumps++;
      });
      expect(jumps, greaterThan(5));
      expect(back, greaterThan(jumps));
    });
  });

  group('the mountain hut', () {
    test('a gust turns it to the window, then back to the fire', () {
      final _Visit v = _Visit(StagePlace.mountainHut, 2)
        ..run(4)
        ..step(StageTouch.gust);
      v.run(2);
      expect(v.headX, lessThan(-.15));
      v.run(2.6);
      expect(v.headX, greaterThan(.15));
    });

    test('the kettle gets a glance', () {
      final _Visit v = _Visit(StagePlace.mountainHut, 2)
        ..run(4)
        ..step(StageTouch.kettle);
      v.run(1.5);
      expect(v.eyesX, greaterThan(.4));
    });

    test('it nods off by the fire, and starts', () {
      final _Visit v = _find(
        StagePlace.mountainHut,
        (_Visit v) => v.lids > .9 && v.headY > .24,
      );
      expect(v.until(() => v.brow > .6 && v.lids < .2, 3), isTrue);
    });
  });

  group('the ship', () {
    test('copy: two nods to the radio', () {
      final _Visit v = _find(
        StagePlace.deepSpace,
        (_Visit v) =>
            v.number('vaisseauRadio') > 0 &&
            v.number('vaisseauNavette') == 0 &&
            v.brow > .1,
      );
      int nods = 0;
      bool low = false;
      v.run(4.5, () {
        if (!low && v.headY > .05) nods++;
        low = v.headY > .05 || low && v.headY > .02;
      });
      expect(nods, 2);
    });

    test('it follows the shuttle', () {
      final _Visit v = _find(
        StagePlace.deepSpace,
        (_Visit v) =>
            v.number('vaisseauNavette') > .15 &&
            v.number('vaisseauNavette') < .2 &&
            v.brow > .15 &&
            v.eyesX < -.3,
      );
      v.run(7);
      expect(v.eyesX, greaterThan(.2));
    });

    test('it wishes on a meteor, eyes shut', () {
      final _Visit v = _find(
        StagePlace.deepSpace,
        (_Visit v) => v.lids > .9 && v.mouth == 1 && v.brow > .2,
        seconds: 120,
      );
      expect(v.headY, lessThan(0));
      expect(v.until(() => v.mouth == 7, 5), isTrue);
    });
  });

  group('the greenhouse', () {
    test('its eyes follow the butterfly, and hold still for it', () {
      final _Visit v = _find(
        StagePlace.greenhouse,
        (_Visit v) => v.number('serrePapillonX') > 0 && v.brow > .3,
        seconds: 12,
      );
      v.run(4);
      // It rests on the pot: no blink scares it.
      v.run(2.5, () => expect(v.lids, lessThan(.5)));
      expect(v.eyesX, greaterThan(.3));
    });

    test('the pollen makes it sneeze, and its hair flies', () {
      final _Visit v = _find(
        StagePlace.greenhouse,
        (_Visit v) => v.mouth == 13 && v.lids > .5,
        seconds: 120,
      );
      expect(v.headY, lessThan(0));
      expect(v.until(() => v.f.wind >= .9, 2), isTrue);
      expect(v.until(() => v.headY > .18 && v.lids > .8, 1), isTrue);
    });

    test('speech stops the sneeze and its wind', () {
      final _Visit v = _find(
        StagePlace.greenhouse,
        (_Visit v) => v.mouth == 13 && v.lids > .5,
        seconds: 120,
      );
      v.avatar.busy = true;
      v.run(3, () {
        expect(v.f.wind, lessThan(.9));
        expect(v.mouth, 0);
      });
    });
  });

  for (final StagePlace place in <StagePlace>[
    StagePlace.cafe,
    StagePlace.trainCompartment,
    StagePlace.mountainHut,
    StagePlace.deepSpace,
    StagePlace.greenhouse,
  ]) {
    test('${place.name}: nothing happens under a mood', () {
      final _Visit v = _Visit(place, 6)..avatar.moody = true;
      v.run(200, () => expect(v.mouth, 0));
    });

    test('${place.name}: no start under reduced motion', () {
      final _Visit v = _Visit(place, 6, calm: true);
      // The ship's radio still gets its nods, lips closed.
      v.run(400, () => expect(v.mouth, lessThanOrEqualTo(1)));
    });
  }
}
