import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';

const double _dt = 1 / 60;
const List<String> _headKeys = <String>[
  'lookX',
  'lookY',
  'roll',
  'gazeX',
  'gazeY',
  'brow',
];

StageLifeFrame _steps(
  StageLife life,
  int frames, {
  StagePlace place = StagePlace.campfire,
  StageActing acting = const StageActing(),
  void Function(StageLifeFrame frame)? check,
}) {
  late StageLifeFrame frame;
  for (int i = 0; i < frames; i++) {
    frame = life.step(_dt, place: place, acting: acting);
    check?.call(frame);
  }
  return frame;
}

void main() {
  group('places', () {
    test('a touched lamp is looked at where it is', () {
      double lookAfterTouch(StagePlace place) {
        final StageLife life = StageLife(seed: 1)..jumpTo(place);
        _steps(life, 5, place: place);
        life.touch(StageTouch.lamp);
        return _steps(life, 40, place: place).numbers['lookX']!;
      }

      expect(lookAfterTouch(StagePlace.livingRoom), lessThan(-.2));
      expect(lookAfterTouch(StagePlace.library), greaterThan(.2));
      expect(lookAfterTouch(StagePlace.greenhouse), greaterThan(.2));
    });

    test('cross-fade settles on the place asked for', () {
      final StageLife life = StageLife(seed: 1);
      _steps(life, 1);
      expect(life.settledPlace, StagePlace.campfire);

      final StageLifeFrame mixing = _steps(
        life,
        5,
        place: StagePlace.mountainHut,
      );
      expect(life.settledPlace, isNull);
      expect(mixing.numbers['bgRefuge'], inExclusiveRange(0, 1));

      final StageLifeFrame hut = _steps(
        life,
        90,
        place: StagePlace.mountainHut,
      );
      expect(life.settledPlace, StagePlace.mountainHut);
      expect(hut.numbers['bgRefuge'], 1);

      final StageLifeFrame back = _steps(life, 90);
      expect(life.settledPlace, StagePlace.campfire);
      expect(back.numbers['bgRefuge'], 0);
    });

    test('light of the hut at rest', () {
      final StageLife life = StageLife(seed: 1)
        ..reduceMotion = true
        ..jumpTo(StagePlace.mountainHut);
      final StageLifeFrame f = _steps(life, 1, place: StagePlace.mountainHut);
      expect(f.colors, <String, int>{
        'cLit': 0xFFFFC1A6,
        'cShade': 0xFF6B9FF8,
        'cRim': 0xFFFFB060,
      });
      expect(f.numbers['rimA'], closeTo(.76, 1e-9));
      // lit by its own hearth, not by the campfire
      expect(f.numbers['foyer_feu'], greaterThan(0));
      expect(f.numbers['fire'], 0);
      expect(f.numbers.containsKey('flambe'), isFalse);
      expect(f.numbers.containsKey('cadre'), isFalse);
    });

    test('the campfire is not heard from another place', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.livingRoom);
      int heard = 0;
      for (int i = 0; i < 200; i++) {
        life
          ..touch(StageTouch.fire)
          ..touch(StageTouch.owl);
        _steps(
          life,
          60,
          place: StagePlace.livingRoom,
          check: (StageLifeFrame f) =>
              heard += f.sounds.length + f.triggers.length + f.events.length,
        );
      }
      expect(heard, 0);
    });

    test('the hut has its own fire: its embers are heard, not the owl', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.mountainHut);
      _steps(life, 10, place: StagePlace.mountainHut);
      final Set<StageSound> heard = <StageSound>{};
      for (final StageTouch touch in <StageTouch>[
        StageTouch.fire,
        StageTouch.owl,
      ]) {
        life.touch(touch);
        _steps(
          life,
          60,
          place: StagePlace.mountainHut,
          check: (StageLifeFrame f) => heard.addAll(f.sounds),
        );
      }
      expect(heard, <StageSound>{StageSound.embers0});
    });
  });

  group('living room', () {
    test('comes over the campfire without showing the hut', () {
      final StageLife life = StageLife(seed: 1);
      _steps(life, 1);
      final StageLifeFrame there = _steps(
        life,
        90,
        place: StagePlace.livingRoom,
        check: (StageLifeFrame f) {
          expect(f.numbers['bgRefuge'], 0);
          expect(f.numbers['lumiereGauche'], f.numbers['bgSalon']);
        },
      );
      expect(life.settledPlace, StagePlace.livingRoom);
      expect(there.numbers['bgSalon'], 1);
      expect(there.numbers['bgFeu'], 0);
      expect(there.numbers['fire'], 0);
      expect(there.numbers['rimA'], closeTo(.72, 1e-9));
      expect(there.colors, <String, int>{
        'cLit': 0xFFF8DCCA,
        'cShade': 0xFF8496C0,
        'cRim': 0xFFFFB468,
      });
    });

    test('leaves for the hut, already there underneath', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.livingRoom);
      _steps(life, 1, place: StagePlace.livingRoom);
      final StageLifeFrame hut = _steps(
        life,
        90,
        place: StagePlace.mountainHut,
        check: (StageLifeFrame f) => expect(f.numbers['bgRefuge'], 1),
      );
      expect(life.settledPlace, StagePlace.mountainHut);
      expect(hut.numbers['bgSalon'], 0);
      expect(hut.numbers['bgFeu'], 0, reason: 'nothing shows of it');
    });

    test('its light changes with the lamp, only its own sounds are heard', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.livingRoom);
      final int warm = _steps(
        life,
        1,
        place: StagePlace.livingRoom,
      ).colors['cLit']!;
      final List<StageSound> sounds = <StageSound>[];
      int triggers = 0;
      for (final StageTouch touch in StageTouch.values) {
        life.touch(touch);
        _steps(
          life,
          120,
          place: StagePlace.livingRoom,
          check: (StageLifeFrame f) {
            sounds.addAll(f.sounds);
            triggers += f.triggers.length;
          },
        );
      }
      expect(sounds, <StageSound>[StageSound.lamp, StageSound.purr]);
      expect(triggers, 0);
      expect(life.lampOn, isFalse);
      final StageLifeFrame dark = _steps(life, 1, place: StagePlace.livingRoom);
      expect(dark.colors['cLit'], 0xFF8290C8);
      expect(dark.colors['cLit'], isNot(warm));
    });

    test('setLamp: a click only when it changes something', () {
      final StageLife life = StageLife(seed: 1);
      _steps(life, 1);
      life.setLamp(on: false);
      expect(life.lampOn, isFalse);
      int clicks = 0;
      void there(int frames) => _steps(
        life,
        frames,
        place: StagePlace.livingRoom,
        check: (StageLifeFrame f) => clicks += f.sounds.length,
      );
      there(90);
      life.setLamp(on: false);
      there(10);
      expect(clicks, 0);
      life.setLamp(on: true);
      there(10);
      expect(clicks, 1);
      expect(life.lampOn, isTrue);
    });
  });

  group('later places', () {
    const Map<StagePlace, String> later = <StagePlace, String>{
      StagePlace.library: 'bgBiblio',
      StagePlace.cafe: 'bgCafe',
      StagePlace.beach: 'bgPlage',
      StagePlace.forestCabin: 'bgForet',
      StagePlace.deepSpace: 'bgVaisseau',
      StagePlace.greenhouse: 'bgSerre',
    };

    test('from any of them to any other: only two show, then one', () {
      for (final StagePlace from in later.keys) {
        for (final StagePlace to in later.keys) {
          if (from == to) continue;
          final StageLife life = StageLife(seed: 1)..jumpTo(from);
          _steps(life, 2, place: from);
          expect(life.onScreen, <StagePlace>{from});
          final StageLifeFrame mixing = _steps(life, 8, place: to);
          expect(life.onScreen, <StagePlace>{from, to});
          expect(mixing.numbers['bgFeu'], 0, reason: '$from to $to');
          final StageLifeFrame there = _steps(life, 120, place: to);
          expect(life.settledPlace, to);
          expect(life.onScreen, <StagePlace>{to});
          for (final MapEntry<StagePlace, String> e in later.entries) {
            expect(there.numbers[e.value], e.key == to ? 1 : 0);
          }
        }
      }
    });

    test('back to the campfire, its fire burns again', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.beach);
      expect(_steps(life, 2, place: StagePlace.beach).numbers['fire'], 0);
      final StageLifeFrame back = _steps(life, 120);
      expect(back.numbers['bgPlage'], 0);
      expect(back.numbers['fire'], greaterThan(.3));
    });

    test('each has its own light on the avatar', () {
      final Set<int> lights = <int>{};
      for (final StagePlace place in later.keys) {
        final StageLife life = StageLife(seed: 1)..jumpTo(place);
        final StageLifeFrame f = _steps(life, 60, place: place);
        lights.add(f.colors['cLit']!);
        expect(f.numbers['lumiereGauche'], inInclusiveRange(0, 1));
      }
      expect(lights, hasLength(later.length));
    });

    test('setLamp works the lamp of the place, else the living room\'s', () {
      for (final StagePlace place in <StagePlace>[
        StagePlace.library,
        StagePlace.deepSpace,
        StagePlace.greenhouse,
      ]) {
        final StageLife life = StageLife(seed: 1)..jumpTo(place);
        _steps(life, 2, place: place);
        expect(life.lampOn, isTrue, reason: place.name);
        life.setLamp(on: false);
        _steps(life, 2, place: place);
        expect(life.lampOn, isFalse, reason: place.name);
        life.setLamp(on: false);
        _steps(life, 2, place: place);
        expect(life.lampOn, isFalse, reason: place.name);
        _steps(life, 120, place: StagePlace.livingRoom);
        expect(life.lampOn, isTrue, reason: 'the living room is untouched');
      }
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.beach);
      _steps(life, 2, place: StagePlace.beach);
      life.setLamp(on: false);
      _steps(life, 120, place: StagePlace.livingRoom);
      expect(life.lampOn, isFalse);
    });

    test('a finger wipes only the café window', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.beach);
      _steps(life, 2, place: StagePlace.beach);
      life.wipe(307, 206);
      expect(
        _steps(life, 60, place: StagePlace.beach).numbers['cafeBuee0'],
        anyOf(isNull, closeTo(.8, .01)),
      );
      _steps(life, 120, place: StagePlace.cafe);
      life.wipe(307, 206);
      expect(
        _steps(life, 30, place: StagePlace.cafe).numbers['cafeBuee0'],
        lessThan(.1),
      );
    });
  });

  group('train', () {
    test('comes over the living room, already there when it leaves', () {
      final StageLife life = StageLife(seed: 1)..jumpTo(StagePlace.livingRoom);
      _steps(life, 1, place: StagePlace.livingRoom);
      final StageLifeFrame there = _steps(
        life,
        90,
        place: StagePlace.trainCompartment,
        check: (StageLifeFrame f) {
          expect(
            f.numbers['lumiereGauche'],
            closeTo(f.numbers['bgSalon']! * (1 - f.numbers['bgTrain']!), 1e-9),
          );
        },
      );
      expect(life.settledPlace, StagePlace.trainCompartment);
      expect(there.numbers['bgTrain'], 1);
      expect(there.numbers['bgFeu'], 0);
      expect(there.numbers['fire'], 0);
      expect(there.numbers['lumiereGauche'], 0);

      final StageLifeFrame hut = _steps(
        life,
        90,
        place: StagePlace.mountainHut,
        check: (StageLifeFrame f) {
          expect(f.numbers['bgRefuge'], 1);
          expect(f.numbers['bgSalon'], 0);
          expect(f.numbers['bgFeu'], 0);
        },
      );
      expect(life.settledPlace, StagePlace.mountainHut);
      expect(hut.numbers['bgTrain'], 0);
    });

    test('from the train to the living room: the room is underneath', () {
      final StageLife life = StageLife(seed: 1)
        ..jumpTo(StagePlace.trainCompartment);
      _steps(life, 1, place: StagePlace.trainCompartment);
      final StageLifeFrame room = _steps(
        life,
        90,
        place: StagePlace.livingRoom,
        check: (StageLifeFrame f) => expect(f.numbers['bgSalon'], 1),
      );
      expect(life.settledPlace, StagePlace.livingRoom);
      expect(room.numbers['bgTrain'], 0);
      expect(room.numbers['lumiereGauche'], 1);
    });

    test('daylight on the avatar; only the curtain answers a touch', () {
      final StageLife life = StageLife(seed: 1)
        ..jumpTo(StagePlace.trainCompartment);
      final StageLifeFrame day = _steps(
        life,
        1,
        place: StagePlace.trainCompartment,
      );
      expect(day.colors['cLit']! & 0xFF, greaterThan(0xE0));
      final List<StageSound> sounds = <StageSound>[];
      int triggers = 0;
      for (final StageTouch touch in StageTouch.values) {
        life.touch(touch);
        _steps(
          life,
          120,
          place: StagePlace.trainCompartment,
          check: (StageLifeFrame f) {
            sounds.addAll(f.sounds);
            triggers += f.triggers.length;
          },
        );
      }
      expect(sounds, <StageSound>[StageSound.curtain]);
      expect(triggers, 0);
      expect(life.curtainOpen, isFalse);
    });

    test('no touch starts the tunnel; startTunnel only works on board', () {
      final StageLife life = StageLife(seed: 1);
      _steps(life, 1);
      life.startTunnel();
      _steps(life, 180, place: StagePlace.trainCompartment);
      expect(life.inTunnel, isFalse);
      for (final StageTouch touch in StageTouch.values) {
        life.touch(touch);
      }
      _steps(life, 180, place: StagePlace.trainCompartment);
      expect(life.inTunnel, isFalse);
      life.startTunnel();
      _steps(life, 180, place: StagePlace.trainCompartment);
      expect(life.inTunnel, isTrue);
      // getting off in the tunnel ends it, sound included
      _steps(life, 1);
      expect(life.inTunnel, isFalse);
      _steps(life, 90);
      final StageLifeFrame again = _steps(
        life,
        2,
        place: StagePlace.trainCompartment,
      );
      expect(again.numbers['trainNoir'], 0);
      expect(again.numbers['trainTunnel'], 0);
    });
  });

  group('acting', () {
    test('pitch up moves the head up', () {
      final StageLife life = StageLife(seed: 1);
      final StageLifeFrame f = _steps(
        life,
        120,
        acting: const StageActing(held: true, pitch: .8, gazeY: .8, yaw: -.6),
      );
      expect(f.numbers['lookY'], lessThan(-.6));
      // The file's eyes go further than the acting asks.
      expect(f.numbers['gazeY'], lessThan(-.45));
      expect(f.numbers['lookX'], lessThan(-.4));
    });

    test('speech takes over, then gives back without a jump', () {
      final StageLife life = StageLife(seed: 1);
      double last = _steps(life, 120).numbers['lookX']!;
      double worst = 0;
      void track(StageLifeFrame f) {
        worst = math.max(worst, (f.numbers['lookX']! - last).abs());
        last = f.numbers['lookX']!;
      }

      final StageLifeFrame spoken = _steps(
        life,
        120,
        acting: const StageActing(speaking: true, yaw: .9, viseme: 10),
        check: track,
      );
      expect(spoken.numbers['lookX'], greaterThan(.7));
      expect(spoken.numbers['viseme'], 10);
      _steps(life, 120, check: track);
      expect(worst, lessThan(.12));
      expect(last.abs(), lessThan(.5));
    });

    test('the finger wins over the acting', () {
      final StageLife life = StageLife(seed: 1)..lookAt(-1, 0);
      final StageLifeFrame f = _steps(
        life,
        120,
        acting: const StageActing(speaking: true, yaw: .9),
      );
      expect(f.numbers['lookX'], lessThan(-.8));
    });

    test('a brow beat shows in silence', () {
      final StageLife life = StageLife(seed: 1);
      final StageLife twin = StageLife(seed: 1);
      final double mood = _steps(
        life,
        30,
        acting: const StageActing(brow: .5),
      ).numbers['brow']!;
      expect(mood - _steps(twin, 30).numbers['brow']!, closeTo(.5, 1e-9));
    });

    test('a new blink serial closes the eyes, the first one does not', () {
      final StageLife life = StageLife(seed: 1);
      final StageLife twin = StageLife(seed: 1);
      const StageActing five = StageActing(blinkSerial: 5);
      // The idle avatar does not blink in its first second.
      expect(_steps(life, 1, acting: five).numbers['blink'], lessThan(-.9));
      _steps(twin, 1);
      double closed = -1;
      _steps(
        life,
        15,
        acting: const StageActing(blinkSerial: 6),
        check: (StageLifeFrame f) =>
            closed = math.max(closed, f.numbers['blink']!),
      );
      expect(closed, greaterThan(.7));
      expect(
        _steps(
          life,
          1,
          acting: const StageActing(blinkSerial: 6),
        ).numbers['blink'],
        closeTo(_steps(twin, 16).numbers['blink']!, 1e-9),
      );
    });
  });

  group('gestures', () {
    for (final AvatarGesture gesture in AvatarGesture.values) {
      test('${gesture.name} is done once and leaves no offset', () {
        final StageLife life = StageLife(seed: 2);
        final StageLife twin = StageLife(seed: 2);
        _steps(life, 30);
        _steps(twin, 30);
        life.play(gesture);
        int done = 0;
        for (int i = 0; i < 180; i++) {
          final StageLifeFrame f = life.step(_dt, place: StagePlace.campfire);
          twin.step(_dt, place: StagePlace.campfire);
          if (life.gestureDone) done++;
          for (final String key in _headKeys) {
            expect(f.numbers[key], inInclusiveRange(-1, 1));
          }
        }
        expect(done, 1);
        final StageLifeFrame f = _steps(life, 1);
        final StageLifeFrame idle = _steps(twin, 1);
        for (final String key in _headKeys) {
          expect(f.numbers[key], closeTo(idle.numbers[key]!, 1e-9));
        }
        expect(f.wave, isFalse);
      });
    }

    test('the drawn and the head gestures show', () {
      for (final AvatarGesture gesture in <AvatarGesture>[
        AvatarGesture.nod,
        AvatarGesture.headshake,
        AvatarGesture.think,
        AvatarGesture.laugh,
      ]) {
        final StageLife life = StageLife(seed: 2);
        final StageLife twin = StageLife(seed: 2);
        life.play(gesture);
        double most = 0;
        for (int i = 0; i < 120; i++) {
          final StageLifeFrame a = life.step(_dt, place: StagePlace.campfire);
          final StageLifeFrame b = twin.step(_dt, place: StagePlace.campfire);
          for (final String key in <String>['lookX', 'lookY']) {
            most = math.max(most, (a.numbers[key]! - b.numbers[key]!).abs());
          }
        }
        expect(most, inInclusiveRange(.25, .45), reason: gesture.name);
      }
      final StageLife life = StageLife(seed: 2)..play(AvatarGesture.wave);
      expect(_steps(life, 120).wave, isTrue);
      expect(_steps(life, 10).wave, isFalse);
    });

    test('an interrupted gesture ends at once and leaves without a jump', () {
      final StageLife life = StageLife(seed: 2);
      final StageLife twin = StageLife(seed: 2);
      final Map<String, double> offsets = <String, double>{};
      double worst = 0;
      int done = 0;
      void run(int frames) {
        for (int i = 0; i < frames; i++) {
          final StageLifeFrame a = life.step(_dt, place: StagePlace.campfire);
          final StageLifeFrame b = twin.step(_dt, place: StagePlace.campfire);
          if (life.gestureDone) done++;
          for (final String key in _headKeys) {
            final double offset = a.numbers[key]! - b.numbers[key]!;
            worst = math.max(worst, (offset - (offsets[key] ?? 0)).abs());
            offsets[key] = offset;
          }
        }
      }

      life.play(AvatarGesture.think);
      run(60);
      expect(done, 0);
      life.play(AvatarGesture.nod);
      run(1);
      expect(done, 1);
      run(180);
      expect(done, 2);
      expect(worst, lessThan(.12));
      expect(
        offsets.values.map((double v) => v.abs()),
        everyElement(lessThan(1e-6)),
      );
    });
  });

  test('reduced motion: still wind, no roll, steady fire, no cross-fade', () {
    final StageLife life = StageLife(seed: 1)..reduceMotion = true;
    final StageLife lively = StageLife(seed: 1);
    double last = _steps(life, 1).numbers['fire']!;
    double worst = 0, livelyLast = _steps(lively, 1).numbers['fire']!;
    double livelyWorst = 0;
    for (int i = 0; i < 3600; i++) {
      if (i % 600 == 0) {
        life.touch(StageTouch.fire);
        lively.touch(StageTouch.fire);
      }
      final StageLifeFrame f = life.step(
        _dt,
        place: StagePlace.campfire,
        acting: const StageActing(held: true, roll: .8),
      );
      expect(f.numbers['vent'], .15);
      expect(f.numbers['roll'], 0);
      worst = math.max(worst, (f.numbers['fire']! - last).abs());
      last = f.numbers['fire']!;
      final double other = lively
          .step(_dt, place: StagePlace.campfire)
          .numbers['fire']!;
      livelyWorst = math.max(livelyWorst, (other - livelyLast).abs());
      livelyLast = other;
    }
    expect(worst, lessThan(.03));
    expect(worst, lessThan(livelyWorst / 2));
    _steps(life, 1, place: StagePlace.mountainHut);
    expect(life.settledPlace, StagePlace.mountainHut);
  });

  test('reduced motion stops the small loops of the file', () {
    final StageLife life = StageLife(seed: 1);
    expect(_steps(life, 1).numbers['vivant'], 1);
    life.reduceMotion = true;
    expect(_steps(life, 1).numbers['vivant'], 0);
  });

  test('reduced motion makes gestures smaller', () {
    double nod(bool reduceMotion) {
      final StageLife life = StageLife(seed: 2)..reduceMotion = reduceMotion;
      final StageLife twin = StageLife(seed: 2)..reduceMotion = reduceMotion;
      life.play(AvatarGesture.nod);
      double most = 0;
      for (int i = 0; i < 60; i++) {
        final double a = life
            .step(_dt, place: StagePlace.campfire)
            .numbers['lookY']!;
        final double b = twin
            .step(_dt, place: StagePlace.campfire)
            .numbers['lookY']!;
        most = math.max(most, (a - b).abs());
      }
      return most;
    }

    expect(nod(true), closeTo(nod(false) * .4, 1e-3));
  });

  test('the same seed gives the same run', () {
    final StageLife a = StageLife(seed: 9);
    final StageLife b = StageLife(seed: 9);
    final StageLife c = StageLife(seed: 10);
    final StageLifeFrame fa = _steps(a, 1800);
    final StageLifeFrame fb = _steps(b, 1800);
    expect(fa.numbers, fb.numbers);
    expect(fa.colors, fb.colors);
    expect(_steps(c, 1800).numbers, isNot(fa.numbers));
  });
}
