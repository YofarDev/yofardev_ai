import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_gesture.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';

const double _dt = 1 / 60;

/// Steps [life] and calls [check] with each frame, which the life reuses.
StageLifeFrame _steps(
  StageLife life,
  int frames, {
  StageActing acting = const StageActing(),
  void Function(StageLifeFrame frame)? check,
}) {
  late StageLifeFrame frame;
  for (int i = 0; i < frames; i++) {
    frame = life.step(_dt, place: StagePlace.campfire, acting: acting);
    check?.call(frame);
  }
  return frame;
}

StageLife _wearing(AvatarCostume costume, {int seed = 1, bool still = false}) {
  final StageLife life = StageLife(seed: seed)
    ..reduceMotion = still
    ..dress(costume, now: true);
  _steps(life, 1);
  return life;
}

/// The smallest and largest value [key] takes over [frames].
(double, double) _range(
  StageLife life,
  String key,
  int frames, {
  StageActing acting = const StageActing(),
}) {
  double low = double.infinity, high = double.negativeInfinity;
  _steps(
    life,
    frames,
    acting: acting,
    check: (StageLifeFrame f) {
      final double v = f.numbers[key]!;
      if (v < low) low = v;
      if (v > high) high = v;
    },
  );
  return (low, high);
}

void main() {
  test('each costume picks its own drawing', () {
    const Map<AvatarCostume, (double, double, double, double)> shown =
        <AvatarCostume, (double, double, double, double)>{
          AvatarCostume.none: (0, 0, 0, 1),
          AvatarCostume.soubrette: (0, 0, 0, 1),
          AvatarCostume.batman: (1, 0, 0, 0),
          AvatarCostume.robocop: (2, 1, 0, 0),
          AvatarCostume.singularity: (0, 0, 1, 1),
        };
    for (final AvatarCostume costume in AvatarCostume.values) {
      final Map<String, double> n = _steps(_wearing(costume), 1).numbers;
      expect(
        (
          n['tenue_corps'],
          n['tenue_robot'],
          n['tenue_espace'],
          n['tenue_visage'],
        ),
        shown[costume],
        reason: costume.name,
      );
    }
  });

  test('a change happens in the dark, once, with a rustle', () {
    final StageLife life = _wearing(AvatarCostume.none);
    final int lit = _steps(life, 1).colors['cLit']!;
    life.dress(AvatarCostume.batman);
    int changes = 0, rustles = 0;
    double body = 0;
    int? atChange;
    _steps(
      life,
      90,
      check: (StageLifeFrame f) {
        rustles += f.sounds
            .where((StageSound s) => s == StageSound.cloth)
            .length;
        if (f.numbers['tenue_corps'] != body) {
          body = f.numbers['tenue_corps']!;
          changes++;
          atChange = f.colors['cLit'];
        }
      },
    );
    expect(life.worn, AvatarCostume.batman);
    expect((changes, rustles), (1, 1));
    int red(int color) => (color >> 16) & 0xFF;
    expect(red(atChange!), lessThan(red(lit) ~/ 5));
    expect(red(_steps(life, 1).colors['cLit']!), greaterThan(red(lit) ~/ 2));
  });

  test('changing back before the dark keeps the clothes', () {
    final StageLife life = _wearing(AvatarCostume.none)
      ..dress(AvatarCostume.robocop);
    _steps(life, 5);
    life.dress(AvatarCostume.none);
    _steps(
      life,
      60,
      check: (StageLifeFrame f) => expect(f.numbers['tenue_corps'], 0),
    );
  });

  group('RoboCop', () {
    test('the head holds its poses and moves between them', () {
      final StageLife life = _wearing(AvatarCostume.robocop, seed: 3);
      double? last;
      int held = 0, moved = 0;
      double jump = 0;
      _steps(
        life,
        60 * 40,
        check: (StageLifeFrame f) {
          final double x = f.numbers['lookX']!;
          if (last != null) {
            final double by = (x - last!).abs();
            by == 0 ? held++ : moved++;
            if (by > jump) jump = by;
          }
          last = x;
          expect(f.numbers['roll'], 0);
        },
      );
      expect(held, greaterThan(moved * 2), reason: 'still most of the time');
      expect(moved, greaterThan(60), reason: 'but not frozen');
      expect(jump, lessThan(.12), reason: 'it never teleports');
    });

    test('the motor is heard, not all the time', () {
      int servos = 0;
      _steps(
        _wearing(AvatarCostume.robocop, seed: 3),
        60 * 60,
        check: (StageLifeFrame f) => servos += f.sounds
            .where((StageSound s) => s == StageSound.servo)
            .length,
      );
      expect(servos, inInclusiveRange(2, 27));
    });

    test('the visor sweeps, faster when it speaks', () {
      int turns(StageActing acting) {
        final StageLife life = _wearing(AvatarCostume.robocop);
        double last = 0;
        int crossings = 0;
        _steps(
          life,
          60 * 20,
          acting: acting,
          check: (StageLifeFrame f) {
            final double at = f.numbers['tenue_balayage']!;
            if (at.sign != last.sign) crossings++;
            last = at;
          },
        );
        return crossings;
      }

      final int idle = turns(const StageActing());
      expect(idle, greaterThan(6));
      expect(turns(const StageActing(speaking: true)), greaterThan(idle * 2));
    });

    test('a sheen crosses the chest, then leaves', () {
      final StageLife life = _wearing(AvatarCostume.robocop);
      final (double low, double high) = _range(life, 'tenue_reflet', 60 * 30);
      expect(low, -1);
      expect(high, greaterThan(.9));
    });

    test('says hello without the drawn salute', () {
      final StageLife life = _wearing(AvatarCostume.robocop)
        ..play(AvatarGesture.wave);
      double arm = 0;
      int done = 0;
      _steps(
        life,
        120,
        check: (StageLifeFrame f) {
          expect(f.wave, isFalse);
          final double at = f.numbers['tenue_bras_d']!;
          if (at.abs() > arm.abs()) arm = at;
          if (life.gestureDone) done++;
        },
      );
      expect(arm, closeTo(-1, .01));
      expect(done, 1);
    });
  });

  test('Batman: the cape moves, opens for a hello, and never past its end', () {
    final StageLife life = _wearing(AvatarCostume.batman);
    final (double low, double high) = _range(life, 'tenue_cape_d', 60 * 20);
    expect(high - low, greaterThan(.15));
    expect(low, greaterThanOrEqualTo(-1));
    life.play(AvatarGesture.wave);
    double widest = 0;
    _steps(
      life,
      90,
      check: (StageLifeFrame f) {
        expect(f.wave, isFalse);
        final double wide =
            f.numbers['tenue_cape_d']! - f.numbers['tenue_cape_g']!;
        if (wide > widest) widest = wide;
      },
    );
    expect(widest, inInclusiveRange(1.3, 2));
  });

  group('the Singularity', () {
    test('drifts, pulses, surges and keeps its own light', () {
      final StageLife life = _wearing(AvatarCostume.singularity);
      for (final String key in <String>[
        'tenue_derive_x',
        'tenue_etoiles0',
        'tenue_etoiles2',
      ]) {
        final (double low, double high) = _range(life, key, 60 * 25);
        expect(high - low, greaterThan(.6), reason: key);
      }
      final (double low, double high) = _range(life, 'tenue_halo', 60 * 30);
      expect(low, inInclusiveRange(.3, .5));
      // The slow pulse alone stops at .68; a surge adds .5 wherever it falls.
      expect(high, inInclusiveRange(.85, 1));
      final StageLifeFrame frame = _steps(life, 1);
      expect(frame.colors['cRim'], 0xFFFF5AE6);
      expect(frame.numbers['rimA'], .8);
    });

    test('still raises the arm to wave', () {
      final StageLife life = _wearing(AvatarCostume.singularity)
        ..play(AvatarGesture.wave);
      expect(_steps(life, 5).wave, isTrue);
    });
  });

  test('the glow follows the voice, for each costume', () {
    for (final AvatarCostume costume in AvatarCostume.drawn) {
      final StageLife life = _wearing(costume);
      expect(_steps(life, 30).numbers['tenue_voix'], closeTo(0, .01));
      expect(
        _steps(
          life,
          30,
          acting: const StageActing(speaking: true, viseme: 3),
        ).numbers['tenue_voix'],
        closeTo(1, .01),
      );
      expect(_steps(life, 90).numbers['tenue_voix'], closeTo(0, .02));
    }
  });

  test('light crosses the glasses and the emblem, then leaves', () {
    for (final (AvatarCostume costume, String key) in <(AvatarCostume, String)>[
      (AvatarCostume.none, 'lunettes_reflet'),
      (AvatarCostume.singularity, 'lunettes_reflet'),
      (AvatarCostume.batman, 'tenue_reflet'),
    ]) {
      final StageLife life = _wearing(costume);
      final (double low, double high) = _range(life, key, 60 * 45);
      expect(low, -1, reason: '$costume');
      expect(high, greaterThan(.9), reason: '$costume');
    }
  });

  test('reduced motion: no scan, sheen, drift, twinkle or cape swell', () {
    for (final (AvatarCostume costume, String key) in <(AvatarCostume, String)>[
      (AvatarCostume.robocop, 'tenue_balayage'),
      (AvatarCostume.robocop, 'tenue_reflet'),
      (AvatarCostume.none, 'lunettes_reflet'),
      (AvatarCostume.batman, 'tenue_reflet'),
      (AvatarCostume.batman, 'tenue_cape_g'),
      (AvatarCostume.singularity, 'tenue_derive_x'),
      (AvatarCostume.singularity, 'tenue_halo'),
      (AvatarCostume.singularity, 'tenue_etoiles1'),
    ]) {
      final StageLife life = _wearing(costume, still: true);
      final (double low, double high) = _range(life, key, 60 * 20);
      expect(high - low, closeTo(0, .001), reason: key);
    }
  });
}
