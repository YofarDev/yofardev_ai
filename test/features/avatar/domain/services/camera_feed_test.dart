import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/performance/performance.dart';
import 'package:yofardev_ai/features/avatar/domain/models/avatar_animation.dart';
import 'package:yofardev_ai/features/avatar/domain/models/performance_intent.dart';
import 'package:yofardev_ai/features/avatar/domain/services/camera_director.dart';
import 'package:yofardev_ai/features/avatar/domain/services/camera_feed.dart';
import 'package:yofardev_ai/features/talking/talking.dart';

void main() {
  late StreamController<PlaybackEvent> playback;
  late StreamController<PerformanceIntent> intents;
  late StreamController<AvatarAnimation> animations;
  late EmotionVector emotion;

  void run(
    void Function(
      FakeAsync async,
      CameraDirector camera,
      List<CameraShot> shots,
    )
    body,
  ) {
    fakeAsync((FakeAsync async) {
      playback = StreamController<PlaybackEvent>.broadcast();
      intents = StreamController<PerformanceIntent>.broadcast();
      animations = StreamController<AvatarAnimation>.broadcast();
      emotion = const EmotionVector();
      final DateTime base = DateTime(2026, 10, 30, 12);
      final CameraDirector camera = CameraDirector(
        now: () => base.add(async.elapsed),
      );
      final CameraFeed feed = CameraFeed(
        camera: camera,
        playback: playback.stream,
        intents: intents.stream,
        animations: animations.stream,
        emotion: () => emotion,
      );
      final List<CameraShot> shots = <CameraShot>[];
      camera.shot.addListener(() => shots.add(camera.shot.value));
      body(async, camera, shots);
      feed.dispose();
      camera.dispose();
      unawaited(playback.close());
      unawaited(intents.close());
      unawaited(animations.close());
    });
  }

  test('a sentence glides to medium, and pushes in', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('Hello there.'));
      async.flushMicrotasks();
      expect(shots.map((CameraShot s) => s.shot).toSet(), <Shot>{Shot.medium});
      expect(shots.first.move, CameraMove.ease);
      expect(shots.first.duration, CameraDirector.mediumPush);
      expect(shots.last.creep, CameraDirector.creepPerSentence);
    });
  });

  test('the emotion intensity earns a close-up on the second sentence', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('One.'));
      async.elapse(CameraDirector.minHold);
      emotion = const EmotionVector(valence: -0.8, arousal: 0.2);
      playback.add(const CaptionEvent('Two.'));
      async.flushMicrotasks();
      expect(shots.last.shot, Shot.closeUp);
    });
  });

  test('intensity is scaled by the emotion intensity and uses arousal', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('One.'));
      async.elapse(CameraDirector.minHold);
      // 0.9 x 0.5 = 0.45 < 0.6: no close-up
      emotion = const EmotionVector(arousal: 0.9, intensity: 0.5);
      playback.add(const CaptionEvent('Two.'));
      async.flushMicrotasks();
      expect(shots.last.shot, isNot(Shot.closeUp));
    });
  });

  test('a low arousal never counts as intensity', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('One.'));
      async.elapse(CameraDirector.minHold);
      emotion = const EmotionVector(arousal: -0.9);
      playback.add(const CaptionEvent('Two.'));
      async.flushMicrotasks();
      expect(shots.last.shot, isNot(Shot.closeUp));
    });
  });

  test('sentences within the reply gap stay one reply', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('One.'));
      async.elapse(CameraDirector.minHold);
      playback.add(const AnimationCompletedEvent());
      async.elapse(const Duration(milliseconds: 800));
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('Is it two?'));
      async.flushMicrotasks();
      // a question, and not the first sentence of a reply: close-up
      expect(shots.last.shot, Shot.closeUp);
    });
  });

  test('a pause longer than the gap ends the reply', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('One.'));
      async.elapse(CameraDirector.minHold);
      playback.add(const AnimationCompletedEvent());
      async.elapse(CameraFeed.replyGap + const Duration(milliseconds: 1));
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('Is it two?'));
      async.flushMicrotasks();
      // the first sentence of a new reply: medium, held (same shot)
      expect(shots.last.shot, Shot.medium);
    });
  });

  test('an interruption stops the reply at once', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('One.'));
      async.elapse(CameraDirector.minHold);
      playback.add(const SpeakingStoppedEvent(interrupted: true));
      playback.add(const SpeakingStartedEvent());
      playback.add(const CaptionEvent('Is it two?'));
      async.flushMicrotasks();
      expect(shots.last.shot, Shot.medium);
    });
  });

  test('a prop out leaves the framing alone: the stage draws none', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      intents.add(const PerformanceIntent(prop: AvatarProp.tablet));
      async.elapse(const Duration(seconds: 10));
      expect(shots, isEmpty);
    });
  });

  test('the listening lean is composing: medium', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      intents.add(const PerformanceIntent(lean: 0.6));
      async.flushMicrotasks();
      expect(shots.last.shot, Shot.medium);
      expect(shots.last.duration, CameraDirector.mediumPush);
    });
  });

  test('a scene event pulls back and holds', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      intents.add(const PerformanceIntent(lean: 0.6));
      async.flushMicrotasks();
      animations.add(const AvatarAnimation.sceneEvent(SceneEvent.flare));
      async.flushMicrotasks();
      expect(shots.last.shot, Shot.wide);
      expect(shots.last.duration, CameraDirector.pullBack);
    });
  });

  test('other animations are ignored', () {
    run((FakeAsync async, CameraDirector camera, List<CameraShot> shots) {
      animations.add(const AvatarAnimation.clothes(true));
      async.flushMicrotasks();
      expect(shots, isEmpty);
    });
  });

  test('the feed hands the tier and its changes to the camera', () {
    fakeAsync((FakeAsync async) {
      final StreamController<QualityTier> tiers =
          StreamController<QualityTier>.broadcast();
      final CameraDirector camera = CameraDirector(now: DateTime.now);
      final CameraFeed feed = CameraFeed(
        camera: camera,
        playback: const Stream<PlaybackEvent>.empty(),
        intents: const Stream<PerformanceIntent>.empty(),
        animations: const Stream<AvatarAnimation>.empty(),
        emotion: () => const EmotionVector(),
        tier: QualityTier.low,
        tierChanges: tiers.stream,
      );
      camera.setSpeaking(true);
      camera.onSentence('One.', intensity: 0);
      expect(camera.shot.value.creep, 0);
      tiers.add(QualityTier.ultra);
      async.flushMicrotasks();
      camera.setSpeaking(false);
      camera.setSpeaking(true);
      camera.onSentence('Two?', intensity: 0.9);
      camera.onSentence('Three.', intensity: 0);
      expect(camera.shot.value.creep, greaterThan(0));
      feed.dispose();
      camera.dispose();
    });
  });
}
