import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/avatar_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/cat_greeting.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/face_pose.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/living_room_life.dart';
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';

const double _dt = 1 / 30;

/// The avatar and the cat, the room first as on the stage.
class _Evening {
  _Evening(int seed) : room = LivingRoomLife(seed), avatar = AvatarLife(seed);

  final StageLifeFrame f = StageLifeFrame()..place = StagePlace.livingRoom;
  final LivingRoomLife room;
  final AvatarLife avatar;

  void step() {
    f.begin(_dt);
    room.advance(f);
    avatar.advance(f);
    f.end();
  }

  /// Seconds until the avatar greets the cat, or null within [seconds].
  double? untilGreeting(double seconds) {
    for (int i = 0; i < seconds / _dt; i++) {
      step();
      if (f.catWatched) return i * _dt;
    }
    return null;
  }
}

void main() {
  test('the eyes close and open slowly, turned to the cat', () {
    final CatGreeting greeting = CatGreeting()..start(answered: true);
    final List<FacePose?> poses = <FacePose?>[];
    int answers = 0;
    for (int i = 0; i < 7 / _dt; i++) {
      if (greeting.step(_dt)) answers++;
      poses.add(greeting.pose);
    }
    FacePose at(double seconds) => poses[(seconds / _dt).round()]!;
    expect(at(1).lid, 0);
    expect(at(1.8).lid, inExclusiveRange(0, 1));
    expect(at(2.4).lid, closeTo(1, 1e-9));
    expect(at(3.7).lid, closeTo(0, 1e-9));
    expect(at(2.4).headX, greaterThan(.25));
    // Then the user is told.
    expect(at(5.5).headX, 0);
    expect(at(5.5).brow, greaterThan(0));
    expect(answers, 1);
    expect(poses.last, isNull);
  });

  test('a snub: no answer, and a small pout', () {
    final CatGreeting greeting = CatGreeting()..start(answered: false);
    for (int i = 0; i < 5.5 / _dt; i++) {
      expect(greeting.step(_dt), isFalse);
    }
    expect(greeting.pose!.brow, lessThan(0));
    expect(greeting.pose!.mouth, 1);
  });

  test('the cat stays awake to see it, then shuts its eyes', () {
    int answered = 0;
    for (int seed = 1; seed <= 12; seed++) {
      final _Evening evening = _Evening(seed);
      expect(evening.untilGreeting(120), inInclusiveRange(44, 105));
      double shut = 0;
      for (int i = 0; i < 3.4 / _dt; i++) {
        evening.step();
        if (i * _dt > 1.2) shut += evening.f.numbers['salonChatClos']!;
      }
      expect(shut, 0, reason: 'seed $seed: asleep while it is greeted');
      bool closed = false;
      for (int i = 0; i < 1.2 / _dt; i++) {
        evening.step();
        closed |= evening.f.numbers['salonChatClos'] == 1;
      }
      if (closed) answered++;
      expect(evening.f.catAnswers, isFalse);
    }
    expect(answered, inInclusiveRange(6, 12));
  });

  test('a finger or speech interrupts it, a mood prevents it', () {
    final _Evening finger = _Evening(1)..untilGreeting(120);
    finger.f.fingerX = -.5;
    // The finger is seen in one frame, and stops it in the next.
    finger
      ..step()
      ..step();
    expect(finger.f.catWatched, isFalse);

    final _Evening speech = _Evening(1)..untilGreeting(120);
    speech.avatar.busy = true;
    speech.step();
    expect(speech.f.catWatched, isFalse);

    final _Evening mood = _Evening(1);
    mood.avatar.moody = true;
    expect(mood.untilGreeting(240), isNull);
  });

  test('leaving the living room ends it', () {
    final _Evening evening = _Evening(1)..untilGreeting(120);
    evening.f.place = StagePlace.campfire;
    evening.step();
    expect(evening.f.catWatched, isFalse);
  });
}
