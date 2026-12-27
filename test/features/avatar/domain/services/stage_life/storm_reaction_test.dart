import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/face_pose.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/library_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/storm_reaction.dart';

const double _dt = 1 / 30;

/// Strikes, then lets [seconds] pass; the poses seen on the way.
List<FacePose?> _strike(
  StormReaction storm, {
  required double wait,
  double seconds = 5,
}) {
  storm.strike(wait);
  return <FacePose?>[
    for (int i = 0; i < seconds / _dt; i++) (storm..step(_dt)).pose,
  ];
}

/// The avatar in the library, with the lightning set off by the test.
class _Library {
  final StageLifeFrame f = StageLifeFrame()..place = StagePlace.library;
  final AvatarLife avatar = AvatarLife(1);

  /// The numbers of each frame; [strike] flashes on the first one.
  List<Map<String, double>> run(double seconds, {double? strike}) =>
      <Map<String, double>>[
        for (int i = 0; i < seconds / _dt; i++)
          _frame(strike: i == 0 ? strike : null),
      ];

  Map<String, double> _frame({double? strike}) {
    f.begin(_dt);
    if (strike != null) {
      f
        ..thunderWait = strike
        ..events.add(StageLifeEvent.lightning);
    }
    avatar.advance(f);
    final Map<String, double> numbers = Map<String, double>.of(f.numbers);
    f.end();
    return numbers;
  }
}

bool _frowned(Map<String, double> n) => n['brow']! < -.4;

void main() {
  test('strikes close together get less and less', () {
    final StormReaction storm = StormReaction();
    final List<StormSize> sizes = <StormSize>[];
    for (int i = 0; i < 3; i++) {
      _strike(storm, wait: 1.5);
      sizes.add(storm.size);
    }
    expect(sizes, <StormSize>[
      StormSize.whole,
      StormSize.glance,
      StormSize.blink,
    ]);
    // A close one always counts.
    _strike(storm, wait: .8);
    expect(storm.size, StormSize.whole);
  });

  test('strikes are forgotten after a while', () {
    final StormReaction storm = StormReaction();
    _strike(storm, wait: 1.5, seconds: 90);
    storm.strike(1.5);
    expect(storm.size, StormSize.whole);
  });

  test('it looks up, braces before the clap, starts at it, then rests', () {
    final List<FacePose?> poses = _strike(StormReaction(), wait: 1.5);
    FacePose? at(double seconds) => poses[(seconds / _dt).round()];
    expect(at(.05), isNull);
    expect(at(.8)!.headY, lessThan(0));
    expect(at(1.35)!.headY, greaterThan(0));
    expect(at(1.35)!.lid, inExclusiveRange(0, 1));
    expect(at(1.6)!.lid, 1);
    expect(at(2.3)!.lid, 0);
    expect(at(4), isNull);
  });

  test('the avatar shuts its eyes at the clap and goes back to its look', () {
    final _Library library = _Library()..run(3);
    final List<Map<String, double>> seen = library.run(6, strike: 1.5);
    expect(seen[(1.8 / _dt).round()]['blink'], greaterThan(.9));
    expect(seen.where(_frowned), isNotEmpty);
    expect(seen.last['viseme'], 0);
    expect(seen.last['brow']!.abs(), lessThan(.05));
  });

  test('a finger, speech or a held head comes before the storm', () {
    final _Library busy = _Library()..run(3);
    busy.avatar.busy = true;
    expect(busy.run(5, strike: 1.5).where(_frowned), isEmpty);

    final _Library finger = _Library()..run(3);
    finger.f.fingerX = .5;
    expect(finger.run(5, strike: 1.5).where(_frowned), isEmpty);

    // Speech that begins between the flash and the clap stops it too.
    final _Library late = _Library()..run(3);
    late.run(.5, strike: 1.5);
    late.avatar.busy = true;
    expect(late.run(5).where(_frowned), isEmpty);
  });

  test('a mood keeps its face', () {
    final _Library library = _Library()..run(3);
    library.avatar.moody = true;
    final List<Map<String, double>> seen = library.run(5, strike: 1.5);
    expect(seen.where(_frowned), isEmpty);
    expect(seen.every((Map<String, double> n) => n['viseme'] == 0), isTrue);
  });

  for (final bool calm in <bool>[false, true]) {
    test('the library tells its lightning (reduced motion: $calm)', () {
      final StageLifeFrame f = StageLifeFrame()..place = StagePlace.library;
      final LibraryLife room = LibraryLife(1)..calm = calm;
      double since = -1, heard = -1;
      for (int i = 0; i < 9 / _dt; i++) {
        f.begin(_dt);
        room.advance(f);
        if (since >= 0) since += _dt;
        if (f.events.contains(StageLifeEvent.lightning)) since = 0;
        if (f.sounds.contains(StageSound.thunder)) heard = since;
        f.end();
      }
      // Without a flash there is nothing to brace for; the thunder still rolls.
      if (calm) {
        expect(since, -1);
      } else {
        expect(heard, closeTo(f.thunderWait, 2 * _dt));
      }
    });
  }
}
