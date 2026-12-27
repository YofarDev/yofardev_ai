import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/beach_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/cafe_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/forest_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/greenhouse_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/hut_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/library_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/place_looks.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/ship_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/train_life.dart';

const double _dt = 1 / 30;
const int _minute = 60 * 30;

/// What the avatar does in a place, read from the numbers it writes.
class _Seen {
  int right = 0, left = 0, middle = 0, frames = 0;
  int turns = 0, sighs = 0, mouths = 0, brows = 0;
  double furthest = 0;
}

_Seen _watch(StagePlace place, {required int seed, int minutes = 20}) {
  final StageLifeFrame f = StageLifeFrame()..place = place;
  final StageLifePart? life = switch (place) {
    StagePlace.library => LibraryLife(seed),
    StagePlace.beach => BeachLife(seed),
    StagePlace.forestCabin => ForestLife(seed),
    StagePlace.cafe => CafeLife(seed),
    StagePlace.trainCompartment => TrainLife(seed),
    StagePlace.mountainHut => HutLife(seed),
    StagePlace.deepSpace => ShipLife(seed),
    StagePlace.greenhouse => GreenhouseLife(seed),
    _ => null,
  };
  final AvatarLife avatar = AvatarLife(seed);
  final _Seen seen = _Seen()..frames = minutes * _minute;
  int side = 0;
  bool deep = false;
  for (int i = 0; i < seen.frames; i++) {
    f.begin(_dt);
    life?.advance(f);
    // The storm has its own tests: here, only what has no cause.
    f.events.remove(StageLifeEvent.lightning);
    avatar.advance(f);
    final double head = f.numbers['lookX']!;
    final int now = head > .14 ? 1 : (head < -.14 ? -1 : 0);
    if (now == 1) seen.right++;
    if (now == -1) seen.left++;
    if (now == 0) seen.middle++;
    if (now != side) seen.turns++;
    side = now;
    final bool big = f.numbers['avatar_souffle']! > 1.25;
    if (big && !deep) seen.sighs++;
    deep = big;
    if (f.numbers['viseme'] != 0) seen.mouths++;
    if (f.numbers['brow']!.abs() > .01) seen.brows++;
    for (final String eye in <String>['gazeX', 'gazeY']) {
      final double v = f.numbers[eye]!.abs();
      if (v > seen.furthest) seen.furthest = v;
    }
    f.end();
  }
  return seen;
}

void main() {
  test('a place shares all of its time between its looks', () {
    for (final List<PlaceLook> looks in placeLooks.values) {
      final double all = looks.fold(
        0,
        (double sum, PlaceLook look) => sum + look.share,
      );
      expect(all, closeTo(1, 1e-9));
    }
  });

  for (final int seed in <int>[1, 7, 47]) {
    test('the library is calm (seed $seed)', () {
      final _Seen seen = _watch(StagePlace.library, seed: seed);
      double part(int frames) => frames / seen.frames;
      // shelves on the right and lamp; shelves on the left and clock; user
      expect(part(seen.right), closeTo(.45, .10));
      expect(part(seen.left), closeTo(.35, .10));
      expect(part(seen.middle), closeTo(.20, .10));
      // nothing without a cause
      expect(seen.mouths, 0);
      expect(seen.brows, 0);
      // one every three to six minutes
      expect(seen.sighs, inInclusiveRange(3, 7));
      expect(seen.furthest, lessThanOrEqualTo(.9));
    });
  }

  test('the living room is calm', () {
    final _Seen seen = _watch(StagePlace.livingRoom, seed: 7);
    // the cat, then the moth and the window
    expect(seen.right / seen.frames, closeTo(.30, .10));
    expect(seen.left / seen.frames, closeTo(.30, .10));
    expect(seen.sighs, inInclusiveRange(3, 7));
    // Only the greeting to the cat moves the brows: six seconds, now and then.
    expect(seen.brows / seen.frames, lessThan(.06));
  });

  test('the beach is calm', () {
    final _Seen seen = _watch(StagePlace.beach, seed: 7);
    // the horizon and the gull; the horizon and the clouds
    expect(seen.right / seen.frames, closeTo(.33, .12));
    expect(seen.left / seen.frames, closeTo(.27, .12));
    // Only the waves, the gull and the contests move the face.
    expect(seen.brows / seen.frames, lessThan(.20));
    expect(seen.mouths / seen.frames, lessThan(.06));
    expect(seen.furthest, lessThanOrEqualTo(.9));
  });

  test('the forest is calm', () {
    final _Seen seen = _watch(StagePlace.forestCabin, seed: 7);
    // the squirrel; the grass (the head hardly turns to the leaves)
    expect(seen.right / seen.frames, closeTo(.25, .10));
    expect(seen.left / seen.frames, closeTo(.15, .08));
    expect(seen.sighs, inInclusiveRange(3, 14));
    // Only the squirrel, the birds and the leaf move the face.
    expect(seen.brows / seen.frames, lessThan(.12));
    expect(seen.mouths / seen.frames, lessThan(.04));
    expect(seen.furthest, lessThanOrEqualTo(.9));
  });

  // Its time on the right and on the left, then at most how much of it the
  // brows and the mouth move.
  for (final (
        StagePlace place,
        double right,
        double left,
        double brows,
        double mouths,
      )
      in <(StagePlace, double, double, double, double)>[
        // the street, the counter and the machine; the street and the cat
        (StagePlace.cafe, .35, .25, .16, .02),
        // the landscape, on either side
        (StagePlace.trainCompartment, .35, .14, .05, .03),
        // the fire and the kettle; the snow at the window
        (StagePlace.mountainHut, .55, .23, .12, .02),
        // the planet and its watch; the planet and the fern
        (StagePlace.deepSpace, .32, .37, .20, .05),
        // the basin and the moth; the big leaf
        (StagePlace.greenhouse, .34, .25, .22, .06),
      ]) {
    test('${place.name} is calm', () {
      final _Seen seen = _watch(place, seed: 7);
      expect(seen.right / seen.frames, closeTo(right, .12));
      expect(seen.left / seen.frames, closeTo(left, .10));
      // Only what happens there moves the face.
      expect(seen.brows / seen.frames, lessThan(brows));
      expect(seen.mouths / seen.frames, lessThan(mouths));
      expect(seen.sighs, lessThan(30));
      expect(seen.furthest, lessThanOrEqualTo(.9));
    });
  }

  test('the campfire keeps its small gestures and its sighs', () {
    final _Seen seen = _watch(StagePlace.campfire, seed: 1);
    expect(seen.mouths, greaterThan(0));
    expect(seen.brows, greaterThan(0));
    expect(seen.sighs, greaterThan(10));
  });

  test('leaving the library gives the small gestures back', () {
    final StageLifeFrame f = StageLifeFrame()..place = StagePlace.library;
    final AvatarLife avatar = AvatarLife(1);
    int mouths = 0;
    void run(int frames) {
      for (int i = 0; i < frames; i++) {
        f.begin(_dt);
        avatar.advance(f);
        if (f.numbers['viseme'] != 0) mouths++;
        f.end();
      }
    }

    run(5 * _minute);
    expect(mouths, 0);
    f.place = StagePlace.campfire;
    run(10 * _minute);
    expect(mouths, greaterThan(0));
  });
}
