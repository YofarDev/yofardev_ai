import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/performance/performance.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/features/avatar/domain/services/camera_director.dart';

/// Runs [body] in a fake-async zone with a director and its emissions.
void _run(
  void Function(
    FakeAsync async,
    CameraDirector director,
    List<CameraShot> shots,
  )
  body,
) {
  fakeAsync((FakeAsync async) {
    final DateTime base = DateTime(2026, 10, 30, 12);
    final CameraDirector director = CameraDirector(
      now: () => base.add(async.elapsed),
    );
    final List<CameraShot> shots = <CameraShot>[];
    director.shot.addListener(() => shots.add(director.shot.value));
    body(async, director, shots);
    director.dispose();
  });
}

void _expectShot(
  CameraShot actual,
  Shot shot,
  CameraMove move, {
  int? ms,
  double? creep,
}) {
  expect(actual.shot, shot);
  expect(actual.move, move);
  if (ms != null) {
    expect(actual.duration, Duration(milliseconds: ms));
  }
  if (creep != null) {
    expect(actual.creep, closeTo(creep, 1e-9));
  }
}

const Duration _ms2499 = Duration(milliseconds: 2499);
const Duration _ms1 = Duration(milliseconds: 1);

void main() {
  group('CameraShot', () {
    test('initial is wide, cut, serial 0', () {
      expect(CameraShot.initial.shot, Shot.wide);
      expect(CameraShot.initial.move, CameraMove.cut);
      expect(CameraShot.initial.duration, Duration.zero);
      expect(CameraShot.initial.creep, 0);
      expect(CameraShot.initial.serial, 0);
    });

    test('equality covers every field, including the serial', () {
      const CameraShot a = CameraShot(
        shot: Shot.medium,
        move: CameraMove.ease,
        duration: Duration(seconds: 1),
        creep: 0.04,
        creepDuration: Duration(seconds: 4),
        serial: 3,
      );
      const CameraShot same = CameraShot(
        shot: Shot.medium,
        move: CameraMove.ease,
        duration: Duration(seconds: 1),
        creep: 0.04,
        creepDuration: Duration(seconds: 4),
        serial: 3,
      );
      const CameraShot other = CameraShot(
        shot: Shot.medium,
        move: CameraMove.ease,
        duration: Duration(seconds: 1),
        creep: 0.04,
        creepDuration: Duration(seconds: 4),
        serial: 4,
      );
      expect(a, same);
      expect(a.hashCode, same.hashCode);
      expect(a, isNot(other));
    });
  });

  group('CameraDirector', () {
    test('starts on the initial shot and emits nothing', () {
      _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
        expect(d.shot.value, CameraShot.initial);
        expect(shots, isEmpty);
      });
    });

    group('rule 1: reduce motion', () {
      test('locks medium with one cut and then emits nothing', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setReduceMotion(true);
          expect(shots, hasLength(1));
          _expectShot(shots.single, Shot.medium, CameraMove.cut);
          expect(shots.single.duration, Duration.zero);

          d.setReduceMotion(true);
          d.setJourney(true);
          d.onSceneEvent();
          d.setProp(AvatarProp.tablet);
          d.setPhase(TalkingPhase.generating);
          d.setComposing(true);
          d.setSpeaking(true);
          d.onSentence('Really?', intensity: 0.9);
          d.setSpeaking(false);
          async.elapse(const Duration(seconds: 30));
          expect(shots, hasLength(1));
        });
      });

      test('everything is still tracked: the right shot resumes', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setReduceMotion(true);
          d.setProp(AvatarProp.tablet);
          expect(shots, hasLength(1));
          d.setReduceMotion(false);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.propInsert, CameraMove.ease, ms: 1000);
        });
      });

      test('turning it off with nothing else going on pulls back to wide', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setReduceMotion(true);
          d.setReduceMotion(false);
          expect(shots, hasLength(1));
          async.elapse(_ms2499);
          expect(shots, hasLength(1));
          async.elapse(_ms1);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 2600);
        });
      });

      test('a medium already on screen is not cut again', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          expect(shots, hasLength(1));
          d.setReduceMotion(true);
          expect(shots, hasLength(1));
        });
      });
    });

    group('rule 2: journey', () {
      test('pulls back to wide in 900 ms and holds until it ends', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setJourney(true);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 900);

          d.setProp(AvatarProp.newspaper);
          d.setPhase(TalkingPhase.generating);
          async.elapse(const Duration(seconds: 20));
          expect(shots, hasLength(2));

          d.setJourney(false);
          expect(shots, hasLength(3));
          _expectShot(shots.last, Shot.propInsert, CameraMove.ease, ms: 1000);
        });
      });

      test('a sentence during a journey frames nothing', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setJourney(true);
          d.setSpeaking(true);
          d.onSentence('Hello there.', intensity: 0);
          expect(shots, isEmpty);
          expect(d.shot.value.shot, Shot.wide);
        });
      });
    });

    group('rule 3: scene event', () {
      test('wide in 900 ms, held 2.5 s, then the next rule applies', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.onSceneEvent();
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 900);

          async.elapse(_ms2499);
          expect(shots, hasLength(2));
          async.elapse(_ms1);
          expect(shots, hasLength(3));
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 1600);
        });
      });

      test('holds the camera against a prop until it ends', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.onSceneEvent();
          d.setProp(AvatarProp.tablet);
          expect(shots, hasLength(2));
          async.elapse(_ms2499);
          expect(shots, hasLength(2));
          async.elapse(_ms1);
          _expectShot(shots.last, Shot.propInsert, CameraMove.ease, ms: 1000);
        });
      });

      test('a second event restarts the 2.5 s hold', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.onSceneEvent();
          async.elapse(const Duration(seconds: 2));
          d.onSceneEvent();
          async.elapse(const Duration(seconds: 2));
          expect(shots, hasLength(2));
          async.elapse(const Duration(milliseconds: 500));
          expect(shots, hasLength(3));
          expect(shots.last.shot, Shot.medium);
        });
      });

      test('journey wins over a scene event', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setJourney(true);
          d.onSceneEvent();
          async.elapse(const Duration(seconds: 5));
          expect(shots, hasLength(0));
          d.setComposing(true);
          expect(shots, isEmpty);
          d.setJourney(false);
          expect(shots, hasLength(1));
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 1600);
        });
      });

      test('while speaking: back to medium when the hold ends, without '
          'waiting for the next sentence', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          d.onSentence('A long first sentence.', intensity: 0);
          d.onSceneEvent();
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 900);
          async.elapse(CameraDirector.sceneHold);
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 1600);
        });
      });
    });

    group('rule 4: prop', () {
      test('pushes to propInsert in 1000 ms', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.tablet);
          expect(shots, hasLength(1));
          _expectShot(shots.single, Shot.propInsert, CameraMove.ease, ms: 1000);
        });
      });

      test('wins over composing and thinking', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.newspaper);
          d.setComposing(true);
          d.setPhase(TalkingPhase.generating);
          expect(shots, hasLength(1));
          expect(shots.single.shot, Shot.propInsert);
        });
      });

      test('putting it away resolves to the next rule', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.tablet);
          d.setComposing(true);
          d.setProp(AvatarProp.none);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 1600);
        });
      });

      test('sentences are counted but frame nothing while a prop is out', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.tablet);
          d.setSpeaking(true);
          d.onSentence('One.', intensity: 0);
          d.onSentence('Two?', intensity: 1);
          expect(shots, hasLength(1));
          expect(shots.single.shot, Shot.propInsert);
        });
      });

      test('after the prop leaves mid-reply the camera returns to medium', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.tablet);
          d.setSpeaking(true);
          expect(shots, hasLength(1));
          d.setProp(AvatarProp.none);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 1600);
        });
      });
    });

    group('rule 5: speaking', () {
      /// Says a sentence and lets the framing hold long enough to change.
      void say(
        FakeAsync async,
        CameraDirector d,
        String text, {
        double intensity = 0,
      }) {
        d.onSentence(text, intensity: intensity);
        async.elapse(CameraDirector.minHold);
      }

      test('a reply starts by gliding to medium, even on a question', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          expect(shots, hasLength(1));
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 1600);
          d.onSentence('Really?', intensity: 0.9);
          // the glide goes on: the sentence only adds its push-in
          expect(shots, hasLength(2));
          _expectShot(
            shots.last,
            Shot.medium,
            CameraMove.ease,
            ms: 0,
            creep: CameraDirector.creepPerSentence,
          );
          expect(shots.last.creepDuration, CameraDirector.creepDuration);
        });
      });

      test('a question earns a close-up; trailing spaces are ignored', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          say(async, d, 'Hello.');
          d.onSentence('How are you?  ', intensity: 0);
          _expectShot(
            shots.last,
            Shot.closeUp,
            CameraMove.ease,
            ms: 1800,
            creep: CameraDirector.creepPerSentence,
          );
        });
      });

      test('intensity 0.6 earns a close-up, 0.59 does not', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          say(async, d, 'Hello.');
          say(async, d, 'Fine.', intensity: 0.59);
          expect(shots.last.shot, Shot.medium);
          say(async, d, 'Wow.', intensity: 0.6);
          expect(shots.last.shot, Shot.closeUp);
        });
      });

      test('a framing holds 6 s before a sentence changes it', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          d.onSentence('Hello.', intensity: 0);
          async.elapse(const Duration(milliseconds: 5999));
          d.onSentence('You?', intensity: 0);
          expect(shots.last.shot, Shot.medium);
          async.elapse(_ms1);
          d.onSentence('Tea?', intensity: 0);
          expect(shots.last.shot, Shot.closeUp);
          async.elapse(const Duration(seconds: 3));
          d.onSentence('I have some.', intensity: 0);
          expect(shots.last.shot, Shot.closeUp);
          async.elapse(const Duration(seconds: 3));
          d.onSentence('It is hot.', intensity: 0);
          _expectShot(shots.last, Shot.medium, CameraMove.ease, ms: 2200);
        });
      });

      test(
        'a long calm reply: a close-up on the fifth sentence, then back',
        () {
          _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
            d.setSpeaking(true);
            final List<Shot> kinds = <Shot>[];
            for (int i = 1; i <= 10; i++) {
              say(async, d, 'Sentence $i.');
              kinds.add(d.shot.value.shot);
            }
            expect(kinds, <Shot>[
              for (int i = 1; i <= 10; i++)
                i % 5 == 0 ? Shot.closeUp : Shot.medium,
            ]);
          });
        },
      );

      test('the sentence count restarts with each reply', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          say(async, d, 'One.');
          d.setSpeaking(false);
          d.setSpeaking(true);
          d.onSentence('Two?', intensity: 1);
          expect(d.shot.value.shot, Shot.medium);
        });
      });

      test('setSpeaking(true) twice does not restart the count', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          say(async, d, 'One.');
          d.setSpeaking(true);
          d.onSentence('Two?', intensity: 0);
          expect(d.shot.value.shot, Shot.closeUp);
        });
      });

      test('creep adds up per sentence, to the cap, and no further', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          d.onSentence('One.', intensity: 0);
          expect(d.shot.value.creep, closeTo(0.035, 1e-9));
          d.onSentence('Two.', intensity: 0);
          expect(d.shot.value.creep, closeTo(CameraDirector.maxCreep, 1e-9));
          final int count = shots.length;
          d.onSentence('Three.', intensity: 0);
          expect(shots, hasLength(count));
        });
      });

      test('a new framing starts the creep over', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          say(async, d, 'One.');
          say(async, d, 'Two.');
          say(async, d, 'Three?');
          _expectShot(shots.last, Shot.closeUp, CameraMove.ease, creep: 0.035);
        });
      });

      test('stopping speech changes nothing at once, then pulls back', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          d.setSpeaking(false);
          async.elapse(_ms2499);
          expect(shots, hasLength(1));
          async.elapse(_ms1);
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 2600);
        });
      });

      test('a sentence late to come: held while the phase is speaking', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setPhase(TalkingPhase.speaking);
          d.setSpeaking(true);
          d.setSpeaking(false);
          async.elapse(const Duration(seconds: 10));
          expect(shots, hasLength(1));
          d.setPhase(TalkingPhase.idle);
          async.elapse(CameraDirector.idleDelay);
          expect(shots.last.shot, Shot.wide);
        });
      });

      test('composing and thinking do not apply while speaking', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setSpeaking(true);
          say(async, d, 'One.');
          d.onSentence('Two?', intensity: 0);
          final int count = shots.length;
          d.setComposing(true);
          d.setPhase(TalkingPhase.generating);
          async.elapse(const Duration(seconds: 10));
          expect(shots, hasLength(count));
        });
      });

      test('the idle timer does not pull back mid-reply', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setComposing(false); // idle timer starts
          d.setSpeaking(true);
          async.elapse(const Duration(seconds: 10));
          expect(shots, hasLength(1));
          expect(shots.single.shot, Shot.medium);
        });
      });
    });

    group('rule 6: composing and thinking', () {
      test('composing pushes to medium in 1600 ms', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          expect(shots, hasLength(1));
          _expectShot(shots.single, Shot.medium, CameraMove.ease, ms: 1600);
        });
      });

      test('generating pushes to medium, idle and speaking do not', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setPhase(TalkingPhase.generating);
          expect(shots, hasLength(1));
          _expectShot(shots.single, Shot.medium, CameraMove.ease, ms: 1600);
        });
        for (final TalkingPhase phase in <TalkingPhase>[
          TalkingPhase.idle,
          TalkingPhase.speaking,
        ]) {
          _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
            d.setPhase(phase);
            expect(shots, isEmpty, reason: phase.name);
          });
        }
      });

      test('stays medium while either condition holds', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setPhase(TalkingPhase.generating);
          d.setComposing(false);
          async.elapse(const Duration(seconds: 10));
          expect(shots, hasLength(1));
          d.setPhase(TalkingPhase.idle);
          async.elapse(CameraDirector.idleDelay);
          expect(shots, hasLength(2));
          expect(shots.last.shot, Shot.wide);
        });
      });
    });

    group('rule 8: idle pull-back', () {
      test('wide, eased 2600 ms, after 2.5 s of nothing', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setComposing(false);
          async.elapse(_ms2499);
          expect(shots, hasLength(1));
          async.elapse(_ms1);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 2600);
        });
      });

      test('is cancelled when something else takes over', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setComposing(false);
          async.elapse(const Duration(seconds: 2));
          d.setComposing(true);
          async.elapse(const Duration(seconds: 10));
          expect(shots, hasLength(1));
        });
      });

      test('a redundant input does not restart the delay', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setComposing(false);
          async.elapse(const Duration(seconds: 2));
          d.setProp(AvatarProp.none);
          d.setPhase(TalkingPhase.idle);
          async.elapse(const Duration(milliseconds: 500));
          expect(shots, hasLength(2));
        });
      });

      test('nothing is emitted when already wide', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.none);
          d.setPhase(TalkingPhase.idle);
          d.setComposing(false);
          d.setSpeaking(false);
          async.elapse(const Duration(seconds: 30));
          expect(shots, isEmpty);
          expect(async.pendingTimers, isEmpty);
        });
      });

      test('follows the prop being put away', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setProp(AvatarProp.tablet);
          d.setProp(AvatarProp.none);
          expect(shots, hasLength(1));
          async.elapse(CameraDirector.idleDelay);
          expect(shots, hasLength(2));
          _expectShot(shots.last, Shot.wide, CameraMove.ease, ms: 2600);
        });
      });
    });

    group('invariants', () {
      test('the camera never cuts (reduce motion aside)', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setPhase(TalkingPhase.generating);
          d.setProp(AvatarProp.tablet);
          d.setProp(AvatarProp.none);
          d.onSceneEvent();
          async.elapse(const Duration(seconds: 3));
          d.setJourney(true);
          d.setJourney(false);
          d.setSpeaking(true);
          for (int i = 0; i < 12; i++) {
            d.onSentence(i.isEven ? 'So.' : 'So?', intensity: i / 12);
            async.elapse(const Duration(seconds: 4));
          }
          d.setSpeaking(false);
          d.setComposing(false);
          d.setPhase(TalkingPhase.idle);
          async.elapse(const Duration(seconds: 10));
          expect(shots.last.shot, Shot.wide);
          expect(
            shots.where((CameraShot s) => s.move == CameraMove.cut),
            isEmpty,
          );
        });
      });

      test('no duplicate emissions for repeated inputs', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setComposing(true);
          d.setPhase(TalkingPhase.generating);
          d.setPhase(TalkingPhase.generating);
          expect(shots, hasLength(1));
          d.setProp(AvatarProp.tablet);
          d.setProp(AvatarProp.newspaper);
          expect(shots, hasLength(2));
          d.setJourney(true);
          d.setJourney(true);
          d.onSceneEvent();
          d.onSceneEvent();
          expect(shots, hasLength(3));
        });
      });

      test('the serial increments on every command', () {
        _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
          d.setComposing(true);
          d.setProp(AvatarProp.tablet);
          d.setProp(AvatarProp.none);
          d.setSpeaking(true);
          d.onSentence('One.', intensity: 0);
          d.onSentence('Two.', intensity: 0);
          for (int i = 0; i < shots.length; i++) {
            expect(shots[i].serial, i + 1);
          }
        });
      });

      test('dispose cancels the timers', () {
        fakeAsync((FakeAsync async) {
          final CameraDirector d = CameraDirector(now: DateTime.now);
          d.setComposing(true);
          d.onSceneEvent();
          d.setComposing(false);
          expect(async.pendingTimers, isNotEmpty);
          d.dispose();
          expect(async.pendingTimers, isEmpty);
        });
      });

      test('a disposed director ignores late inputs', () {
        fakeAsync((FakeAsync async) {
          final CameraDirector d = CameraDirector(now: DateTime.now);
          d.dispose();
          d.setComposing(true);
          d.onSentence('Late.', intensity: 1);
          expect(async.pendingTimers, isEmpty);
        });
      });
    });
  });

  group('quality tier', () {
    test('low: the framings glide, with no creep', () {
      _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
        d.setTier(QualityTier.low);
        d.setSpeaking(true);
        d.onSentence('One.', intensity: 0);
        d.onSentence('Two.', intensity: 0);
        expect(shots, hasLength(1));
        _expectShot(shots.single, Shot.medium, CameraMove.ease, creep: 0);
        async.elapse(CameraDirector.minHold);
        d.onSentence('Three?', intensity: 0);
        _expectShot(shots.last, Shot.closeUp, CameraMove.ease, creep: 0);
        expect(shots.last.creepDuration, Duration.zero);
      });
    });

    test('high keeps the push-in', () {
      _run((FakeAsync async, CameraDirector d, List<CameraShot> shots) {
        d.setTier(QualityTier.high);
        d.setSpeaking(true);
        d.onSentence('One.', intensity: 0);
        _expectShot(shots.last, Shot.medium, CameraMove.ease, creep: 0.035);
      });
    });
  });
}
