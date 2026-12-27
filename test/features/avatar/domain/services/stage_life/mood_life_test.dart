import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_mood.dart';
import 'package:yofardev_ai/core/models/performance/viseme.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/mood_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';

const double _dt = 1 / 60;

StageLifeFrame _run(
  StageLife life,
  double seconds,
  StageActing acting, {
  void Function(StageLifeFrame frame)? check,
}) {
  late StageLifeFrame frame;
  for (int i = 0; i < (seconds / _dt).round(); i++) {
    frame = life.step(_dt, place: StagePlace.library, acting: acting);
    check?.call(frame);
  }
  return frame;
}

StageLife _life() => StageLife(seed: 1)..jumpTo(StagePlace.library);

void main() {
  test('each mood has its own face, and leaves it for the plain one', () {
    final Set<String> seen = <String>{};
    for (final AvatarMood mood in AvatarMood.values) {
      final StageLife life = _life();
      _run(life, .5, const StageActing());
      final Map<String, double> n = _run(
        life,
        4,
        StageActing(mood: mood),
      ).numbers;
      final MoodFace face = MoodFace.of(mood);
      expect(n['bendL'], closeTo(face.bendL, 1e-9), reason: mood.name);
      expect(n['bendR'], closeTo(face.bendR, 1e-9), reason: mood.name);
      expect(n['browTilt'], closeTo(face.browTilt, 1e-9), reason: mood.name);
      expect(n['blink'], greaterThanOrEqualTo(face.lid - 1e-9));
      seen.add(
        '${face.brow} ${face.browTilt} ${face.bendL} ${face.bendR} '
        '${face.gazeX} ${face.gazeY}',
      );

      final Map<String, double> back = _run(
        life,
        1,
        const StageActing(),
      ).numbers;
      for (final String key in <String>['bendL', 'bendR', 'browTilt']) {
        expect(back[key], closeTo(0, 1e-9), reason: '${mood.name} $key');
      }
    }
    expect(seen, hasLength(AvatarMood.values.length));
  });

  test('a mood comes and goes without a jump', () {
    final StageLife life = _life();
    final Map<String, double> last = <String, double>{};
    void smooth(StageLifeFrame f) {
      for (final String key in <String>[
        'bendL',
        'bendR',
        'browTilt',
        'lookX',
        'lookY',
        'roll',
      ]) {
        final double value = f.numbers[key]!;
        expect(((last[key] ?? value) - value).abs(), lessThan(.35));
        last[key] = value;
      }
    }

    // Each change comes before the one before it is over.
    for (final AvatarMood mood in <AvatarMood>[
      AvatarMood.neutral,
      AvatarMood.sad,
      AvatarMood.surprised,
      AvatarMood.angry,
      AvatarMood.happy,
      AvatarMood.neutral,
    ]) {
      _run(life, .15, StageActing(mood: mood), check: smooth);
    }
  });

  test('no yawn and no pout over a mood, for ten minutes', () {
    final StageLife life = _life();
    const StageActing sad = StageActing(mood: AvatarMood.sad);
    _run(life, 1, sad);
    final Set<double> mouths = <double>{};
    final Set<double> brows = <double>{};
    _run(
      life,
      600,
      sad,
      check: (StageLifeFrame f) {
        mouths.add(f.numbers['viseme']!);
        brows.add(double.parse(f.numbers['brow']!.toStringAsFixed(6)));
      },
    );
    expect(mouths, <double>{Viseme.pp.index.toDouble()});
    expect(brows, <double>{MoodFace.of(AvatarMood.sad).brow});
  });

  test('a surprise opens the mouth, then closes it', () {
    final StageLife life = _life();
    const StageActing surprised = StageActing(mood: AvatarMood.surprised);
    _run(life, .5, const StageActing());
    expect(_run(life, 1, surprised).numbers['viseme'], Viseme.oh.index);
    expect(_run(life, 3, surprised).numbers['viseme'], Viseme.sil.index);
  });

  test('the speech keeps the mouth, the mood keeps its corners', () {
    final StageLife life = _life();
    final Map<String, double> n = _run(
      life,
      2,
      StageActing(
        mood: AvatarMood.angry,
        speaking: true,
        viseme: Viseme.aa.index,
        brow: .3,
      ),
    ).numbers;
    expect(n['viseme'], Viseme.aa.index);
    expect(n['bendL'], closeTo(-.8, 1e-9));
    expect(n['brow'], closeTo(-.3, .15));
    // The head and the eyes are the speech's.
    expect(n['gazeY'], closeTo(0, .02));
  });

  test('a finger leads the eyes whatever the mood', () {
    final StageLife life = _life();
    final StageLife plain = _life();
    const StageActing thinking = StageActing(mood: AvatarMood.thinking);
    _run(life, 3, thinking);
    _run(plain, 3, const StageActing());
    life.lookAt(-.8, .8);
    plain.lookAt(-.8, .8);
    final Map<String, double> a = _run(life, 2, thinking).numbers;
    final Map<String, double> b = _run(plain, 2, const StageActing()).numbers;
    for (final String key in <String>['lookX', 'gazeX', 'gazeY']) {
      expect(a[key], closeTo(b[key]!, .02), reason: key);
    }
  });

  test('a thought glances back at the viewer; reduced motion does not', () {
    int glances(StageLife life) {
      int count = 0;
      // The glance under way when the count starts is not counted.
      bool away = false;
      const StageActing thinking = StageActing(mood: AvatarMood.thinking);
      _run(life, 3, thinking);
      _run(
        life,
        20,
        thinking,
        check: (StageLifeFrame f) {
          // Two thresholds: the idle eyes keep moving around the pose.
          final double up = -f.numbers['gazeY']!;
          if (away && up < .25) {
            count++;
            away = false;
          } else if (up > .6) {
            away = true;
          }
        },
      );
      return count;
    }

    expect(glances(_life()), 3);
    expect(glances(_life()..reduceMotion = true), 0);
  });
}
