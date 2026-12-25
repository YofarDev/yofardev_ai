import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/beach_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/cafe_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/covering_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/forest_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/greenhouse_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/library_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/ship_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/workshop_life.dart';

const double _dt = 1 / 60;
const int _fiveMinutes = 5 * 60 * 60;

typedef _Ranges = Map<String, (double, double)>;

/// A place, what each number it writes may be, and what each touch sounds like.
typedef _Case = ({
  CoveringLife Function() make,
  _Ranges ranges,
  Map<StageTouch, StageSound> sounds,
});

const (double, double) _part = (0, 1);

_Ranges _parts(List<String> names) => <String, (double, double)>{
  for (final String name in names) name: _part,
};

final List<_Case> _places = <_Case>[
  (
    make: () => LibraryLife(3, clock: () => DateTime(2026, 1, 1, 15, 30)),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'pluieA',
        'pluieB',
        'biblioNuagesA',
        'biblioNuagesB',
        'biblioLampe',
        'biblioHalo',
        'eclair',
        'foudreVue',
        'biblioMinute',
        'biblioHeure',
      ]),
      'foudre': (0, 2),
      'biblioBalancier': (-1, 1),
    },
    // the storm answers later: the thunder comes after the flash
    sounds: <StageTouch, StageSound>{
      StageTouch.lamp: StageSound.lamp,
      StageTouch.clock: StageSound.chime,
      StageTouch.storm: StageSound.thunder,
    },
  ),
  (
    make: () => CafeLife(3),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'pluieA',
        'pluieB',
        'cafeNuagesA',
        'cafeNuagesB',
        'cafePassant',
        'cafeTasse',
        'cafePlein',
        'cafeCoule',
        'cafeServie',
        'cafeFumet',
        'cafeVapeur',
        'cafeChatSouffle',
        'cafeLampes',
        'cafeReverbere',
        for (int i = 0; i < 24; i++) 'cafeBuee$i',
      ]),
      'cafePassantPas': (-3, 0),
    },
    sounds: <StageTouch, StageSound>{
      StageTouch.espresso: StageSound.steam,
      StageTouch.window: StageSound.wipe,
    },
  ),
  (
    make: () => BeachLife(3),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'plageNuagesA',
        'plageNuagesB',
        'plageNuagesC',
        'plageVagueB',
        'plageMouille',
        'plageOiseaux',
        'plageMouette',
        'plageMouetteTete',
        'plageMouetteCorps',
        'plageVol',
        'plageAiles',
      ]),
      'plageVague': (0, 1.5),
    },
    sounds: <StageTouch, StageSound>{StageTouch.seagull: StageSound.gull},
  ),
  (
    make: () => ForestLife(3),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'foretRayonA',
        'foretRayonB',
        'foretTaches',
        'foretPoussiere',
        'foretLampe',
        'foretOiseaux',
        'foretEcureuil',
        'foretEcureuilSouffle',
      ]),
      'foretVentA': (-1.4, 1.4),
      'foretVentB': (-1.4, 1.4),
      'foretVentC': (-1, 1),
      'foretEcureuilX': (430, 610),
      'foretEcureuilY': (10, 215),
      'foretEcureuilR': (-1.6, 1.6),
      'foretEcureuilPose': (0, 2),
      'foretEcureuilSens': (-1, 1),
      'foretEcureuilQueue': (-.4, .4),
      for (int i = 0; i < 10; i++) ...<String, (double, double)>{
        'foretFeuille${i}Y': (-80, 1125),
        'foretFeuille${i}T': (-1, 1),
      },
    },
    sounds: <StageTouch, StageSound>{
      StageTouch.squirrel: StageSound.scurry,
      StageTouch.branch: StageSound.leaves,
    },
  ),
  (
    make: () => ShipLife(3),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'vaisseauEtoiles',
        'vaisseauNuages',
        'vaisseauMeteore',
        'vaisseauMeteoreT',
        'vaisseauNavette',
        'vaisseauLampes',
        'vaisseauNuit',
        'vaisseauRadio',
      ]),
      'vaisseauChaine': (-.2, .2),
      'vaisseauChaineY': (0, 15),
      'vaisseauFougere': (-.04, .04),
    },
    sounds: <StageTouch, StageSound>{
      StageTouch.lamp: StageSound.click,
      StageTouch.shuttle: StageSound.radio,
    },
  ),
  (
    make: () => WorkshopLife(3),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'atelierNuages',
        'atelierVol',
        'atelierMouettes',
        'atelierFlou',
        'atelierSoleil',
        'atelierPoussiere',
        'atelierLampe',
      ]),
      'atelierHelice': (0, 6.3),
      'atelierBalance': (-.06, .06),
    },
    sounds: <StageTouch, StageSound>{
      StageTouch.plane: StageSound.propeller,
      StageTouch.seagull: StageSound.gull,
    },
  ),
  (
    make: () => GreenhouseLife(3),
    ranges: <String, (double, double)>{
      ..._parts(<String>[
        'pluieA',
        'pluieB',
        'serreAmpoule',
        'serreLampe',
        'serreGoutte',
        'serreOndeA',
        'serreOndeB',
      ]),
      'serreBrumeA': (-1, 1),
      'serreBrumeB': (-1, 1),
      'serreLierre': (-1, 1),
      'serreFeuilleA': (-.12, .12),
      'serreFeuilleB': (-.12, .12),
      'serreFeuilleC': (-.12, .12),
      'serrePot': (-.06, .06),
      'serrePapillonX': (-90, 920),
    },
    sounds: <StageTouch, StageSound>{
      StageTouch.lamp: StageSound.click,
      StageTouch.plant: StageSound.leaves,
      StageTouch.water: StageSound.drip,
    },
  ),
];

/// Runs [life] for [frames] frames, touching [touch] on the first one.
StageLifeFrame _run(
  CoveringLife life, {
  StageLifeFrame? frame,
  int frames = _fiveMinutes,
  StageTouch? touch,
  void Function(StageLifeFrame frame, int at)? check,
}) {
  final StageLifeFrame f = frame ?? StageLifeFrame();
  for (int i = 0; i < frames; i++) {
    f.begin(_dt);
    if (i == 0 && touch != null) f.touches.add(touch);
    life.advance(f);
    check?.call(f, i);
    f.end();
  }
  return f;
}

/// The highest [name] gets while [life] runs.
double _most(
  CoveringLife life,
  String name, {
  StageLifeFrame? frame,
  int frames = _fiveMinutes,
  StageTouch? touch,
}) {
  double most = double.negativeInfinity;
  _run(
    life,
    frame: frame,
    frames: frames,
    touch: touch,
    check: (StageLifeFrame f, int _) {
      if (f.numbers[name]! > most) most = f.numbers[name]!;
    },
  );
  return most;
}

void main() {
  for (final _Case place in _places) {
    final String name = place.make().place.name;

    for (final bool calm in <bool>[false, true]) {
      test('$name stays in range for five minutes, touched all along '
          '(calm: $calm)', () {
        final CoveringLife life = place.make()..calm = calm;
        final List<StageTouch> touches = life.touches.toList();
        final StageLifeFrame f = StageLifeFrame();
        String? bad;
        for (int i = 0; i < _fiveMinutes; i++) {
          f.begin(_dt);
          if (i % 137 == 0) f.touches.add(touches[i ~/ 137 % touches.length]);
          life.advance(f);
          for (final MapEntry<String, double> e in f.numbers.entries) {
            final (double, double)? range = place.ranges[e.key];
            final bool ok = range == null
                ? e.value.isFinite
                : e.value >= range.$1 - 1e-9 && e.value <= range.$2 + 1e-9;
            if (!ok) bad ??= '${e.key} = ${e.value} at ${f.t} s';
          }
          f.end();
        }
        expect(bad, isNull);
        // the gull does not fly under reduced motion
        expect(
          f.numbers.keys,
          containsAll(
            place.ranges.keys.where((String n) => !calm || n != 'plageAiles'),
          ),
        );
      });
    }

    test('$name: each touch is heard, and nothing else is', () {
      for (final StageTouch touch in place.sounds.keys) {
        final List<StageSound> heard = <StageSound>[];
        final CoveringLife life = place.make();
        expect(life.touches, contains(touch));
        _run(
          life,
          frames: 130,
          touch: touch,
          check: (StageLifeFrame f, int _) => heard.addAll(f.sounds),
        );
        expect(heard, contains(place.sounds[touch]), reason: touch.name);
      }
    });
  }

  group('library', () {
    test('the hands tell the time, once round when touched', () {
      final LibraryLife room = LibraryLife(
        3,
        clock: () => DateTime(2026, 1, 1, 15, 30),
      );
      final StageLifeFrame f = _run(room, frames: 1);
      expect(f.numbers['biblioMinute'], closeTo(.5, 1e-9));
      expect(f.numbers['biblioHeure'], closeTo(3.5 / 12, 1e-9));
      _run(room, frame: f, frames: 40, touch: StageTouch.clock);
      expect(f.numbers['biblioMinute'], isNot(closeTo(.5, .05)));
      _run(room, frame: f, frames: 200);
      expect(f.numbers['biblioMinute'], closeTo(.5, 1e-9));
    });

    test('lightning lights the avatar too; no flash under reduced motion', () {
      final LibraryLife room = LibraryLife(3);
      final StageLifeFrame f = _run(room, frames: 30);
      final int before = room.lit;
      expect(
        _most(room, 'eclair', frame: f, frames: 12, touch: StageTouch.storm),
        greaterThan(.7),
      );
      expect(room.lit, isNot(before));
      expect(
        _most(LibraryLife(3)..calm = true, 'eclair', touch: StageTouch.storm),
        0,
      );
    });

    test('at most three flashes a second, even when the storm is teased', () {
      final LibraryLife room = LibraryLife(3);
      final StageLifeFrame f = StageLifeFrame();
      final List<int> flashes = <int>[];
      double last = 0;
      for (int i = 0; i < 60 * 20; i++) {
        f.begin(_dt);
        if (i % 6 == 0) f.touches.add(StageTouch.storm);
        room.advance(f);
        final double now = f.numbers['eclair']!;
        if (now > last + .3) flashes.add(i);
        last = now;
        f.end();
      }
      for (int i = 3; i < flashes.length; i++) {
        expect(flashes[i] - flashes[i - 3], greaterThanOrEqualTo(60));
      }
    });
  });

  group('café', () {
    test('a finger clears the glass under it, and the fog comes back', () {
      final CafeLife cafe = CafeLife(3);
      final StageLifeFrame f = _run(cafe, frames: 30);
      expect(f.numbers['cafeBuee0'], closeTo(.8, .01));
      f
        ..begin(_dt)
        ..rubs.add((307, 206))
        ..touches.add(StageTouch.window);
      cafe.advance(f);
      f.end();
      _run(cafe, frame: f, frames: 30);
      expect(f.numbers['cafeBuee0'], lessThan(.1));
      expect(f.numbers['cafeBuee23'], closeTo(.8, .01));
      _run(cafe, frame: f, frames: 60 * 50);
      expect(f.numbers['cafeBuee0'], closeTo(.8, .01));
    });

    test('a coffee pours, steams on the counter, then is cleared', () {
      final CafeLife cafe = CafeLife(3);
      final StageLifeFrame f = _run(cafe, frames: 30);
      expect(f.numbers['cafeServie'], 0);
      _run(cafe, frame: f, frames: 60 * 3, touch: StageTouch.espresso);
      expect(f.numbers['cafeCoule'], 1);
      expect(f.numbers['cafeTasse'], 1);
      _run(cafe, frame: f, frames: 60 * 5);
      expect(f.numbers['cafeServie'], 1);
      expect(f.numbers['cafeFumet'], greaterThan(.9));
      _run(cafe, frame: f, frames: 60 * 45);
      expect(f.numbers['cafeServie'], 0);
    });
  });

  group('beach', () {
    test('the gull flies away, then sits on its post again', () {
      final BeachLife beach = BeachLife(3);
      final StageLifeFrame f = _run(beach, frames: 30);
      _run(beach, frame: f, frames: 60, touch: StageTouch.seagull);
      expect(f.numbers['plageMouette'], 0);
      expect(f.numbers['plageVol'], 1);
      _run(beach, frame: f, frames: 60 * 22);
      expect(f.numbers['plageMouette'], 1);
      expect(f.numbers['plageVol'], 0);
    });

    test('a called wave comes higher than the others, soon', () {
      expect(_most(BeachLife(3), 'plageVague', frames: 60 * 11), lessThan(.95));
      expect(
        _most(
          BeachLife(3),
          'plageVague',
          frames: 60 * 11,
          touch: StageTouch.wave,
        ),
        greaterThan(1.4),
      );
    });

    test('reduced motion: the gull calls and stays', () {
      final BeachLife beach = BeachLife(3)..calm = true;
      final StageLifeFrame f = _run(beach, frames: 30);
      _run(beach, frame: f, frames: 60, touch: StageTouch.seagull);
      expect(f.numbers['plageMouette'], 1);
      expect(f.numbers['plageVol'], 0);
    });
  });

  group('forest', () {
    test('the squirrel runs away, then comes back to its spot', () {
      final ForestLife forest = ForestLife(3);
      final StageLifeFrame f = _run(forest, frames: 30);
      _run(forest, frame: f, frames: 90, touch: StageTouch.squirrel);
      expect(f.numbers['foretEcureuil'], 0);
      _run(forest, frame: f, frames: 60 * 19);
      expect(f.numbers['foretEcureuil'], 1);
      expect(f.numbers['foretEcureuilX'], 604);
      expect(f.numbers['foretEcureuilPose'], 0);
    });

    test('a shaken branch drops leaves; not under reduced motion', () {
      int falling({required bool calm}) {
        final StageLifeFrame f = _run(
          ForestLife(3)..calm = calm,
          frames: 60,
          touch: StageTouch.branch,
        );
        return <int>[
          for (int i = 0; i < 10; i++)
            if (f.numbers['foretFeuille${i}Y']! > 0) i,
        ].length;
      }

      expect(falling(calm: false), greaterThanOrEqualTo(7));
      expect(falling(calm: true), 0);
    });
  });

  group('ship', () {
    test('a touch on the planet brings a meteor, a second one the shuttle', () {
      final ShipLife ship = ShipLife(3);
      final StageLifeFrame f = _run(ship, frames: 30);
      _run(ship, frame: f, frames: 30, touch: StageTouch.planet);
      expect(f.numbers['vaisseauMeteore'], greaterThan(.5));
      expect(f.numbers['vaisseauNavette'], 0);
      _run(ship, frame: f, frames: 30, touch: StageTouch.planet);
      expect(f.numbers['vaisseauNavette'], greaterThan(0));
    });

    test('the rush carries the stars; not under reduced motion', () {
      double gone({required bool calm, StageTouch? touch}) {
        final ShipLife ship = ShipLife(3)..calm = calm;
        final StageLifeFrame f = _run(ship, frames: 1);
        final double from = f.numbers['vaisseauEtoiles'] ?? 0;
        _run(ship, frame: f, frames: 300, touch: touch);
        return (f.numbers['vaisseauEtoiles'] ?? 0) - from;
      }

      final double usual = gone(calm: false);
      expect(gone(calm: false, touch: StageTouch.warp), greaterThan(usual * 8));
      expect(gone(calm: true, touch: StageTouch.warp), 0);
    });
  });

  group('workshop', () {
    test('the propeller blurs, then stops', () {
      final WorkshopLife shop = WorkshopLife(3);
      final StageLifeFrame f = _run(shop, frames: 30);
      _run(shop, frame: f, frames: 10, touch: StageTouch.plane);
      expect(f.numbers['atelierFlou'], 1);
      _run(shop, frame: f, frames: 60 * 8);
      expect(f.numbers['atelierFlou'], 0);
      final double angle = f.numbers['atelierHelice']!;
      _run(shop, frame: f, frames: 60);
      expect(f.numbers['atelierHelice'], angle);
    });

    test('a touch on the sky brings the seaplane, the next one the gulls', () {
      final WorkshopLife shop = WorkshopLife(3);
      final StageLifeFrame f = _run(shop, frames: 30);
      _run(shop, frame: f, frames: 30, touch: StageTouch.sky);
      expect(f.numbers['atelierVol'], greaterThan(0));
      expect(f.numbers['atelierMouettes'], 0);
      _run(shop, frame: f, frames: 30, touch: StageTouch.sky);
      expect(f.numbers['atelierMouettes'], greaterThan(0));
    });
  });

  group('greenhouse', () {
    test('a drop falls to the basin and rings spread', () {
      final GreenhouseLife house = GreenhouseLife(3);
      final StageLifeFrame f = _run(house, frames: 60 * 2);
      expect(f.numbers['serreOndeA'], 1);
      double lowest = 0;
      int drips = 0;
      _run(
        house,
        frame: f,
        frames: 150,
        check: (StageLifeFrame f, int _) {
          drips += f.sounds.length;
          final double? y = f.numbers['serreGoutteY'];
          if (y != null && y > lowest) lowest = y;
        },
      );
      expect(lowest, greaterThan(830));
      expect(drips, 1);
    });

    test('the butterfly rests on the pot; it never comes when calm', () {
      bool rested({required bool calm}) {
        bool seen = false;
        _run(
          GreenhouseLife(3)..calm = calm,
          frames: 60 * 20,
          check: (StageLifeFrame f, int _) => seen |=
              f.numbers['serrePapillonX'] == 590 &&
              f.numbers['serrePapillonY'] == 204,
        );
        return seen;
      }

      expect(rested(calm: false), isTrue);
      expect(rested(calm: true), isFalse);
    });
  });

  test(
    'the lamps: off, then on again, and the light on the avatar follows',
    () {
      for (final CoveringLife Function() make in <CoveringLife Function()>[
        () => LibraryLife(3),
        () => ShipLife(3),
        () => GreenhouseLife(3),
      ]) {
        final CoveringLife place = make();
        final LampLife lamp = place as LampLife;
        final StageLifeFrame f = _run(place, frames: 30);
        final int warm = place.lit;
        expect(lamp.lampOn, isTrue);
        _run(place, frame: f, frames: 180, touch: StageTouch.lamp);
        expect(lamp.lampOn, isFalse, reason: place.place.name);
        expect(place.lit, isNot(warm), reason: place.place.name);
        _run(place, frame: f, frames: 180, touch: StageTouch.lamp);
        expect(lamp.lampOn, isTrue);
        expect(place.lit, warm, reason: place.place.name);
      }
    },
  );
}
