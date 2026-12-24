// Traces of the stage camera for judging its moves: the real CameraFeed,
// CameraDirector and StageCamera at 60 fps through scripted replies. Runs
// under `flutter test`; the JSON goes to CAMERA_OUT:
//
//   CAMERA_OUT=camera.json flutter test tool/camera_trace_test.dart
//
// Every frame of every scenario gives the zoom, the translation and where
// the face's centre is on the stage (px). The console gets one line per
// scenario: the shots, the largest step of one frame and the cuts.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yofardev_ai/core/models/performance/performance.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/talking_phase.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart';
import 'package:yofardev_ai/features/avatar/domain/models/avatar_animation.dart';
import 'package:yofardev_ai/features/talking/talking.dart';

const Duration _dt = Duration(microseconds: 16667);

/// The middle of the drawn face, artboard px.
const Offset _face = Offset(422, 668);

typedef _Step = ({double at, void Function(_Rig rig) run});

class _Rig {
  _Rig() {
    feed = CameraFeed(
      camera: camera,
      playback: playback.stream,
      intents: intents.stream,
      animations: animations.stream,
      emotion: () => emotion,
    );
  }

  /// The scenario's time (the test's timers run on a fake clock too).
  DateTime time = DateTime(2026);
  late final CameraDirector camera = CameraDirector(now: () => time);
  final StageCameraView view = StageCameraView();
  final StreamController<PlaybackEvent> playback =
      StreamController<PlaybackEvent>.broadcast(sync: true);
  final StreamController<PerformanceIntent> intents =
      StreamController<PerformanceIntent>.broadcast(sync: true);
  final StreamController<AvatarAnimation> animations =
      StreamController<AvatarAnimation>.broadcast(sync: true);
  EmotionVector emotion = const EmotionVector();
  late final CameraFeed feed;

  void start(String text) {
    playback.add(const SpeakingStartedEvent());
    camera.setPhase(TalkingPhase.speaking);
    playback.add(CaptionEvent(text));
  }

  void end() => playback.add(const AnimationCompletedEvent());

  void dispose() {
    feed.dispose();
    camera.dispose();
  }
}

/// A reply: `generating` at [ask], then sentences (start, seconds, text).
List<_Step> _reply(
  double ask,
  List<(double, double, String)> sentences,
) => <_Step>[
  (at: ask, run: (_Rig r) => r.camera.setPhase(TalkingPhase.generating)),
  for (final (double at, double length, String text) in sentences) ...<_Step>[
    (at: at, run: (_Rig r) => r.start(text)),
    (at: at + length, run: (_Rig r) => r.end()),
  ],
  (
    at: sentences.last.$1 + sentences.last.$2 + 0.1,
    run: (_Rig r) => r.camera.setPhase(TalkingPhase.idle),
  ),
];

final Map<String, List<_Step>> _scenarios = <String, List<_Step>>{
  // Slow first sentence: the push to medium is over when it starts.
  'reply': _reply(0.5, <(double, double, String)>[
    (3, 3.2, 'Good evening.'),
    (6.5, 5.5, 'The fire is warm tonight.'),
    (12.3, 2.4, 'I kept you a place.'),
    (15, 6, 'The owl has been watching the path since the sun went down.'),
    (21.3, 3, 'Do you want some tea?'),
    (24.6, 3, 'I have some left.'),
  ]),
  // The first sentence starts during the push to medium.
  'quick': _reply(0.5, <(double, double, String)>[
    (1.1, 2.5, 'Yes.'),
    (3.9, 3, 'Of course.'),
  ]),
  // No thinking at all: a demo line, from the whole stage.
  'cold': <_Step>[
    (at: 0.5, run: (_Rig r) => r.start('Hello there.')),
    (at: 3.5, run: (_Rig r) => r.end()),
    (at: 3.6, run: (_Rig r) => r.camera.setPhase(TalkingPhase.idle)),
  ],
  // Two seconds of synthesis between two sentences.
  'slowVoice': _reply(0.5, <(double, double, String)>[
    (3, 3, 'One moment.'),
    (8.2, 3, 'Here it is.'),
    (15.5, 3, 'And that is all.'),
  ]),
  // The fire flares in the middle of a sentence.
  'sceneEvent': <_Step>[
    ..._reply(0.5, <(double, double, String)>[
      (3, 7, 'Look at the fire, how it dances when the wind comes.'),
      (10.3, 3, 'It likes you.'),
    ]),
    (
      at: 5,
      run: (_Rig r) =>
          r.animations.add(const AvatarAnimation.sceneEvent(SceneEvent.flare)),
    ),
  ],
};

void main() {
  final Map<String, dynamic> out = <String, dynamic>{};
  for (final (String name, Size size) in <(String, Size)>[
    ('phone', const Size(393, 873)),
    ('tablet', const Size(800, 1280)),
    ('desktop', const Size(1280, 800)),
  ]) {
    for (final MapEntry<String, List<_Step>> scenario in _scenarios.entries) {
      testWidgets('$name ${scenario.key}', (WidgetTester tester) async {
        final _Rig rig = _Rig();
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: StageCamera(
              shot: rig.camera.shot,
              view: rig.view,
              child: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump();
        final List<_Step> steps = <_Step>[...scenario.value]
          ..sort((_Step a, _Step b) => a.at.compareTo(b.at));
        final double length = steps.last.at + 6;
        final List<List<num>> frames = <List<num>>[];
        final List<String> log = <String>[];
        int next = 0;
        int serial = rig.camera.shot.value.serial;
        double worst = 0;
        double worstAt = 0;
        double previousZoom = 1;
        for (double t = 0; t < length; t += 1 / 60) {
          rig.time = DateTime(
            2026,
          ).add(Duration(microseconds: (t * 1e6).round()));
          while (next < steps.length && steps[next].at <= t) {
            steps[next++].run(rig);
          }
          await tester.pump(_dt);
          final StageFrame f = rig.view.frame;
          final Offset face = StageFraming.artboardToStage(
            _face,
            size,
            frame: f,
          );
          final CameraShot shot = rig.camera.shot.value;
          if (shot.serial != serial) {
            serial = shot.serial;
            log.add(
              '${t.toStringAsFixed(1)}s ${shot.move.name} ${shot.shot.name} '
              '${previousZoom.toStringAsFixed(3)}>${f.zoom.toStringAsFixed(3)}',
            );
          }
          final double step = (f.zoom - previousZoom).abs();
          if (step > worst) {
            worst = step;
            worstAt = t;
          }
          previousZoom = f.zoom;
          frames.add(<num>[
            double.parse(t.toStringAsFixed(3)),
            f.zoom,
            f.translate.dx,
            f.translate.dy,
            face.dx,
            face.dy,
          ]);
        }
        out['$name/${scenario.key}'] = frames;
        // ignore: avoid_print
        print(
          'TRACE $name/${scenario.key}: worst frame step '
          '${(worst * 100).toStringAsFixed(2)} % at '
          '${worstAt.toStringAsFixed(1)}s | ${log.join(' | ')} | peak '
          '${frames.map((List<num> f) => f[1].toDouble()).reduce(math.max).toStringAsFixed(3)}',
        );
        await tester.pumpWidget(const SizedBox());
        rig.dispose();
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }
  tearDownAll(() {
    final String? path = Platform.environment['CAMERA_OUT'];
    if (path != null) {
      File(path).writeAsStringSync(jsonEncode(out));
    }
  });
}
