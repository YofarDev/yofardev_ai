import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/app.dart';
import 'package:yofardev_ai/core/di/service_locator.dart';
import 'package:yofardev_ai/core/models/avatar_config.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/models/demo_script.dart';
import 'package:yofardev_ai/core/models/llm_config.dart';
import 'package:yofardev_ai/core/models/performance/quality_tier.dart';
import 'package:yofardev_ai/core/models/weather_report.dart';
import 'package:yofardev_ai/core/services/agent/agent_tool.dart';
import 'package:yofardev_ai/core/services/audio/foley_service.dart';
import 'package:yofardev_ai/core/services/llm/fake_llm_service.dart';
import 'package:yofardev_ai/core/services/quality/quality_tier_service.dart';
import 'package:yofardev_ai/core/services/world/tablet_weather_source.dart';
import 'package:yofardev_ai/core/services/world/world_state_service.dart';
import 'package:yofardev_ai/features/avatar/avatar.dart' hide StagePlace;
import 'package:yofardev_ai/features/avatar/domain/services/stage_life/stage_life_frame.dart';
import 'package:yofardev_ai/features/chat/chat.dart';
import 'package:yofardev_ai/features/home/presentation/widgets/home_content_stack.dart';
import 'package:yofardev_ai/features/talking/talking.dart';

import 'support/canned_weather_tool.dart';
import 'support/frame_grabber.dart';
import 'support/phonon_capture_synthesizer.dart';

/// Plays one scripted run of the showcase film in the real app, on the drawn
/// stage. macOS only; NOT part of `flutter test` or `scripts/fverify.sh`:
///
///     flutter test integration_test/film_capture_test.dart -d macos \
///       --dart-define=RUN=hello
///
/// The real `App` boots on an in-memory store with no network: replies come
/// from `FakeLlmService`, the weather from a canned tool. The voice, the
/// sounds, the touches and the drawing are the app's own. A screen capture
/// makes the footage; this file logs the run's timeline and keeps small, sparse
/// grabs to line both up. The runs and their lines are in
/// `film/stage/PLAN.md`.
///
/// Output: `<SHOW_OUT, or the app's cache dir>/wow/<run>/`, printed as
/// `FILM_DIR <path>`.
const String _runName = String.fromEnvironment('RUN', defaultValue: 'hello');
const String _showOut = String.fromEnvironment('SHOW_OUT');

/// `x,y` and `width,height` of the window (macOS stops rendering a covered
/// one). Untouched when empty.
const String _winPos = String.fromEnvironment('WIN_POS');
const String _winSize = String.fromEnvironment('WIN_SIZE');
const int _grabMs = int.fromEnvironment('GRAB_MS', defaultValue: 250);
const String _pxr = String.fromEnvironment('PXR', defaultValue: '0.25');

sealed class _Step {
  const _Step();
}

class _Wait extends _Step {
  const _Wait(this.ms);

  final int ms;
}

/// A finger on [touch] in the place on screen.
class _Tap extends _Step {
  const _Tap(this.touch);

  final StageTouch touch;
}

/// A finger on the train's curtain (not one of `RiveStageView.zones`).
class _TapCurtain extends _Step {
  const _TapCurtain();
}

/// A finger that wipes the window, to and fro.
class _Wipe extends _Step {
  const _Wipe();
}

/// A line typed and sent, then the whole reply.
class _Say extends _Step {
  const _Say(this.user, this.responses);

  final String user;
  final List<FakeLlmResponse> responses;
}

class _Run {
  const _Run(this.scene, this.steps, {this.hour = 21, this.rain = 0});

  final AvatarScene scene;
  final List<_Step> steps;

  /// The local hour the world clock is pinned to.
  final int hour;
  final double rain;
}

FakeLlmResponse _reply(String message, {String? mood}) => FakeLlmResponse(
  jsonBody: jsonEncode(<String, String>{'message': message, 'mood': ?mood}),
);

_Run _touchRun(AvatarScene scene, _Step touch, {int hour = 15}) => _Run(
  scene,
  <_Step>[const _Wait(1500), touch, const _Wait(5000)],
  hour: hour,
);

final Map<String, _Run> _runs = <String, _Run>{
  'lamp': const _Run(AvatarScene.livingRoom, <_Step>[
    _Wait(1500),
    _Tap(StageTouch.lamp),
    _Wait(3500),
    _Tap(StageTouch.lamp),
    _Wait(8000),
  ]),
  'hello': _Run(AvatarScene.livingRoom, <_Step>[
    _Say('Hey, anyone home?', <FakeLlmResponse>[
      _reply(
        '[g:wave]Oh, hi! Come in, I was just talking to the cat.',
        mood: 'happy',
      ),
    ]),
    _Say('I got the job!', <FakeLlmResponse>[
      _reply("You did? That's wonderful!", mood: 'surprised'),
    ]),
    _Say('But I broke your mug.', <FakeLlmResponse>[
      _reply('Oh. Not the blue one.', mood: 'sad'),
    ]),
  ]),
  'weather': _Run(AvatarScene.cafe, <_Step>[
    _Say('Do I need an umbrella in Tokyo?', <FakeLlmResponse>[
      const FakeLlmResponse(
        jsonBody: '',
        toolCalls: <FakeToolCall>[
          FakeToolCall(
            name: 'getCurrentWeather',
            arguments: <String, dynamic>{'location': 'Tokyo'},
          ),
        ],
      ),
      _reply('Eighteen degrees and light rain. So, yes.', mood: 'happy'),
    ]),
  ], hour: 15),
  'touch_owl': _touchRun(
    AvatarScene.campfire,
    const _Tap(StageTouch.owl),
    hour: 22,
  ),
  'touch_kettle': _touchRun(
    AvatarScene.mountainHut,
    const _Tap(StageTouch.kettle),
  ),
  'touch_curtain': _touchRun(AvatarScene.trainCompartment, const _TapCurtain()),
  'touch_window': _touchRun(AvatarScene.cafe, const _Wipe()),
  'touch_gull': _touchRun(AvatarScene.beach, const _Tap(StageTouch.seagull)),
  'touch_squirrel': _touchRun(
    AvatarScene.forestCabin,
    const _Tap(StageTouch.squirrel),
  ),
  'touch_plant': _touchRun(
    AvatarScene.greenhouse,
    const _Tap(StageTouch.plant),
  ),
  'storm': const _Run(
    AvatarScene.library,
    <_Step>[_Wait(9000), _Tap(StageTouch.storm), _Wait(7000)],
    hour: 23,
    rain: 1,
  ),
  'tour': _Run(AvatarScene.livingRoom, <_Step>[
    _Say('Show me what you can do.', <FakeLlmResponse>[
      _reply(
        "[scene:library][mood:happy]Come in, it's pouring. "
        '[s:lightning][mood:surprised]Did you see that? '
        '[scene:mountainHut][mood:sad]Brr. Too cold. '
        "[scene:beach][mood:happy]Let's try the beach. "
        '[scene:deepSpace][costume:singularity][mood:thinking]'
        'Or somewhere further. '
        '[scene:campfire][costume:none][mood:happy]And back home.',
      ),
    ]),
  ]),
  'goodnight': _Run(AvatarScene.campfire, <_Step>[
    _Say('Goodnight!', <FakeLlmResponse>[
      _reply("[g:wave]Goodnight. I'll keep the fire going.", mood: 'happy'),
    ]),
    const _Wait(8000),
  ], hour: 23),
};

/// Refuses every connection and counts the attempts.
class _NoNetwork extends HttpOverrides {
  final List<String> urls = <String>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (Uri url, String? proxyHost, int? proxyPort) {
          urls.add(url.toString());
          return Future<ConnectionTask<Socket>>.error(
            SocketException('network disabled by the film capture: $url'),
          );
        };
}

/// The app's own player; also logs what played, for the film's mix.
class _LoggingFoleyPlayer implements FoleyPlayer {
  _LoggingFoleyPlayer(this.onPlay);

  final void Function(String asset) onPlay;
  final AudioPlayersFoleyPlayer _player = AudioPlayersFoleyPlayer();

  @override
  Future<void> play(String asset, double volume) {
    onPlay(asset);
    return _player.play(asset, volume);
  }

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

/// Lets real time pass with the engine producing frames.
Future<void> _settle(WidgetTester tester, int ms) async {
  await tester.pump();
  await Future<void>.delayed(Duration(milliseconds: ms));
  await tester.pump();
}

/// Moves and sizes the app's window, then brings it to the front.
Future<void> _parkWindow() async {
  if (_winPos.isEmpty) {
    return;
  }
  await Process.run('osascript', <String>[
    '-e',
    'tell application "System Events" to tell '
        '(first application process whose unix id is $pid)\n'
        'set position of window 1 to {$_winPos}\n'
        '${_winSize.isEmpty ? '' : 'set size of window 1 to {$_winSize}\n'}'
        'set frontmost to true\n'
        'end tell',
  ]);
}

/// An unfocused window reports `inactive`, and the app then rests: stay
/// resumed, and only log what the system says.
Future<void> _stayResumed(
  WidgetTester tester,
  void Function(String state) onState,
) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.lifecycle.name,
    SystemChannels.lifecycle.codec.encodeMessage('AppLifecycleState.resumed'),
    (_) {},
  );
  SystemChannels.lifecycle.setMessageHandler((String? message) async {
    onState(message ?? '');
    return null;
  });
}

void main() {
  final IntegrationTestWidgetsFlutterBinding binding =
      IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  // Fingers come as device pointers: the binding paints a crosshair on the
  // test's own.
  binding.shouldPropagateDevicePointerEvents = true;

  testWidgets('film capture: $_runName', (WidgetTester tester) async {
    final _Run run = _runs[_runName]!;
    final _NoNetwork network = _NoNetwork();
    HttpOverrides.global = network;
    addTearDown(() {
      HttpOverrides.global = null;
      getIt<FakeLlmService>().deactivate();
    });

    final Directory root = Directory(
      '${_showOut.isEmpty ? (await getTemporaryDirectory()).path : _showOut}'
      '/wow/$_runName',
    );
    if (root.existsSync()) {
      root.deleteSync(recursive: true);
    }
    final Directory frameDir = Directory('${root.path}/frames')
      ..createSync(recursive: true);
    final Directory audioDir = Directory('${root.path}/audio')
      ..createSync(recursive: true);

    // In-memory store: the owner's chats, configs and keys are never touched.
    const LlmConfig config = LlmConfig(
      id: 'film',
      label: 'Film (scripted)',
      baseUrl: 'http://127.0.0.1:9',
      apiKey: 'none',
      model: 'scripted',
    );
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{
      'llm_configs': jsonEncode(<Map<String, dynamic>>[config.toJson()]),
      'current_llm_config_id': config.id,
      'language': 'en',
    });

    // ---- the timeline, on one clock
    final Stopwatch clock = Stopwatch();
    int clockStartEpochMs = 0;
    final List<Map<String, Object?>> samples = <Map<String, Object?>>[];
    final List<Map<String, Object?>> events = <Map<String, Object?>>[];
    void log(
      String type, [
      Map<String, Object?> more = const <String, Object?>{},
    ]) {
      if (clock.isRunning) {
        events.add(<String, Object?>{
          'ms': clock.elapsedMilliseconds,
          'type': type,
          ...more,
        });
      }
    }

    final PhononCaptureSynthesizer voice = PhononCaptureSynthesizer(audioDir);
    await setupServiceLocator(
      ttsSynthesizer: voice,
      tools: <AgentTool>[
        CannedWeatherTool(
          onReport: (WeatherReport r) => getIt<TabletWeatherSource>().report(r),
        ),
      ],
      foleyPlayer: () => _LoggingFoleyPlayer((String asset) {
        final String name = asset.split('/').last;
        final int end = name.lastIndexOf(RegExp('[_.]'));
        log('foley', <String, Object?>{
          'kind': end < 0 ? name : name.substring(0, end),
          'file': 'assets/$asset',
        });
      }),
    );
    await bootstrapApp();
    await tester.pumpWidget(const App());
    if (Platform.isMacOS) {
      await _parkWindow();
    }
    await _stayResumed(
      tester,
      (String state) => log('lifecycle', <String, Object?>{'state': state}),
    );
    await voice.ensureReady();
    await _settle(tester, 3000);

    final BuildContext home = tester.element(find.byType(HomeContentStack));
    final ChatCubit chat = home.read<ChatCubit>();
    final AvatarCubit avatar = home.read<AvatarCubit>();
    final WorldStateService world = getIt<WorldStateService>();
    if (!chat.state.functionCallingEnabled) {
      chat.toggleFunctionCalling();
    }
    // A new chat starts in a random place.
    final AvatarConfig start = AvatarConfig(
      background: run.scene,
      costume: AvatarCostume.none,
    );
    await chat.updateAvatar(start);
    avatar.onNewAvatarConfig(chat.state.currentChat.id, start);
    final DateTime today = DateTime.now();
    DateTime at(int hour) => DateTime(today.year, today.month, today.day, hour);
    world
      ..applyWeather(
        WeatherReport(conditionId: 800, sunrise: at(7), sunset: at(19)),
      )
      ..pinClock(at(run.hour))
      // After the weather, which sets the rain.
      ..setRain(run.rain);
    addTearDown(() => world.pinClock(null));
    final QualityTierService quality = getIt<QualityTierService>()
      ..forceTier(QualityTier.ultra);
    addTearDown(() => quality.forceTier(null));
    await _settle(tester, 5000);
    expect(avatar.state.scene, run.scene);

    final List<FakeLlmResponse> responses = <FakeLlmResponse>[
      for (final _Say say in run.steps.whereType<_Say>()) ...say.responses,
    ];
    final FakeLlmService llm = getIt<FakeLlmService>()
      ..activate(responses, title: 'Film');

    // ---- recording
    // The recorder starts on this line and needs a few seconds.
    // ignore: avoid_print
    print('FILM ready $_runName');
    await _settle(tester, 4500);
    clockStartEpochMs = DateTime.now().millisecondsSinceEpoch;
    clock.start();

    bool speaking = false;
    int starts = 0;
    int lastSpeech = 0;
    final StreamSubscription<PlaybackEvent> playback =
        getIt<TtsPlaybackService>().events.listen((PlaybackEvent e) {
          switch (e) {
            case SpeakingStartedEvent():
              speaking = true;
              starts++;
              log('start');
            case SpeakingStoppedEvent(:final bool interrupted):
              speaking = false;
              log('stop', <String, Object?>{'interrupted': interrupted});
            case SpeechPrerollEvent():
              log('preroll');
            case CaptionEvent(:final String text):
              log('caption', <String, Object?>{'text': text});
            default:
              return;
          }
          lastSpeech = clock.elapsedMilliseconds;
        });
    addTearDown(playback.cancel);
    AvatarState seen = avatar.state;
    final StreamSubscription<AvatarState> changes = avatar.stream.listen((
      AvatarState s,
    ) {
      if (s.scene != seen.scene) {
        log('scene', <String, Object?>{'name': s.scene.name});
      }
      if (s.avatar.costume != seen.avatar.costume) {
        log('costume', <String, Object?>{'name': s.avatar.costume.name});
      }
      if (s.mood != seen.mood) {
        log('mood', <String, Object?>{'name': s.mood.name});
      }
      if (s.sceneEvent.seq != seen.sceneEvent.seq) {
        log('sceneEvent', <String, Object?>{
          'name': s.sceneEvent.sceneEvent.name,
        });
      }
      if (s.gestureEvent.seq != seen.gestureEvent.seq) {
        log('gesture', <String, Object?>{'name': s.gestureEvent.gesture.name});
      }
      seen = s;
    });
    addTearDown(changes.cancel);
    final Timer sampler = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => samples.add(<String, Object?>{
        'ms': clock.elapsedMilliseconds,
        'scene': avatar.state.scene.name,
        'costume': avatar.state.avatar.costume.name,
        'mood': avatar.state.mood.name,
        'speaking': speaking,
        'tool': chat.state.activeTool,
      }),
    );
    addTearDown(sampler.cancel);
    final FrameGrabber grabber = FrameGrabber(
      binding.renderViews.first,
      frameDir,
      interval: const Duration(milliseconds: _grabMs),
      pixelRatio: double.parse(_pxr),
    )..start(clock);
    addTearDown(grabber.stop);

    // ---- the run
    final RenderBox stage = tester.renderObject<RenderBox>(
      find.byType(RiveStageView),
    );

    StagePlace place() =>
        StagePlace.values.byName(avatar.state.scene.onStage.name);

    /// [p], in the place's own artboard px, in window px: the inverse of
    /// `RiveStageView.toPlace` / `toArtboard`, both a scale and a move.
    Offset toWindow(Offset p) {
      final StagePlace at = place();
      final Size size = stage.size;
      Offset art(Offset local) =>
          at == StagePlace.campfire || at == StagePlace.mountainHut
          ? RiveStageView.toPlace(local, size, RiveStageView.cadreFor(size, at))
          : RiveStageView.toArtboard(local, size);
      final Offset origin = art(Offset.zero);
      final double scale = art(const Offset(1, 0)).dx - origin.dx;
      return stage.localToGlobal((p - origin) / scale);
    }

    final TestPointer finger = TestPointer(7);
    void send(PointerEvent e) => binding.handlePointerEventForSource(
      e,
      source: TestBindingEventSource.device,
    );
    Future<void> tapAt(Offset p, String name) async {
      final Size window = binding.renderViews.first.size;
      expect(
        (Offset.zero & window).contains(p),
        isTrue,
        reason: '$name is outside the window: $p in $window',
      );
      log('tap', <String, Object?>{'name': name, 'x': p.dx, 'y': p.dy});
      send(finger.down(p));
      await _settle(tester, 80);
      send(finger.up());
      await tester.pump();
    }

    Rect zoneOf(StageTouch touch) => avatar.state.scene == AvatarScene.campfire
        ? (touch == StageTouch.owl
              ? RiveStageView.owlZone
              : RiveStageView.fireZone)
        : RiveStageView.zones[place()]![touch]!;

    for (final _Step step in run.steps) {
      switch (step) {
        case _Wait(:final int ms):
          await _settle(tester, ms);
        case _Tap(:final StageTouch touch):
          await tapAt(toWindow(zoneOf(touch).center), touch.name);
        case _TapCurtain():
          await tapAt(
            toWindow(RiveStageView.leftCurtainZone.center),
            'curtain',
          );
        case _Wipe():
          final Rect r = zoneOf(StageTouch.window).deflate(45);
          final List<Offset> corners = <Offset>[
            r.topLeft,
            r.topRight,
            r.centerLeft,
            r.centerRight,
            r.bottomLeft,
          ].map(toWindow).toList();
          log('dragStart', <String, Object?>{'name': 'window'});
          send(finger.down(corners.first));
          for (int k = 1; k < corners.length; k++) {
            const int steps = 26;
            for (int i = 1; i <= steps; i++) {
              final Offset p = Offset.lerp(
                corners[k - 1],
                corners[k],
                Curves.easeInOut.transform(i / steps),
              )!;
              log('dragPoint', <String, Object?>{'x': p.dx, 'y': p.dy});
              send(finger.move(p));
              await tester.pump();
              await Future<void>.delayed(const Duration(milliseconds: 16));
            }
          }
          send(finger.up());
          log('dragEnd', <String, Object?>{'name': 'window'});
        case final _Say say:
          await _say(tester, say, log);
          final int before = starts;
          final int left = llm.remainingResponses - say.responses.length;
          final int by = clock.elapsedMilliseconds + 90000;
          await tester.testTextInput.receiveAction(TextInputAction.send);
          // The reply is over after a long silence: a sentence can take
          // seconds to synthesise.
          while (llm.remainingResponses > left ||
              starts == before ||
              speaking ||
              clock.elapsedMilliseconds - lastSpeech < 4500) {
            expect(
              clock.elapsedMilliseconds,
              lessThan(by),
              reason: 'the reply never ended',
            );
            await _settle(tester, 100);
          }
          log('turnEnd');
      }
    }
    await _settle(tester, 3000);

    // ---- the end
    sampler.cancel();
    await grabber.stop();
    await playback.cancel();
    await changes.cancel();
    clock.stop();
    File('${root.path}/timeline.json').writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert(<String, Object?>{
        'run': _runName,
        'size': <double>[grabber.size?.width ?? 0, grabber.size?.height ?? 0],
        'frames': <Map<String, int>>[
          for (final ({int index, int ms}) f in grabber.frames)
            <String, int>{'i': f.index, 'ms': f.ms},
        ],
        'samples': samples,
        'events': events,
        'audio': <Map<String, String>>[
          for (final ({String text, String file}) a in voice.spoken)
            <String, String>{
              'text': a.text,
              'file': a.file,
              'voiceEffect':
                  File(
                    a.file.replaceFirst(RegExp(r'\.wav$'), '_fx.wav'),
                  ).existsSync()
                  ? 'costume'
                  : 'none',
            },
        ],
        'clockStartEpochMs': clockStartEpochMs,
      }),
    );
    // ignore: avoid_print
    print('FILM_DIR ${root.path}');

    expect(network.urls, isEmpty);
    expect(starts, voice.spoken.length, reason: 'a sentence was not spoken');
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Types [say]'s line into the composer, at a person's pace.
Future<void> _say(
  WidgetTester tester,
  _Say say,
  void Function(String type, [Map<String, Object?> more]) log,
) async {
  final Finder field = find.byType(TextField);
  // The binding skips a field it thinks still has the keyboard, and sending
  // took the focus away: the second line would not be typed.
  tester.binding.focusedEditable = null;
  // No tap: its crosshair would be in the picture.
  await tester.showKeyboard(field);
  await _settle(tester, 700);
  log('typing', <String, Object?>{'text': say.user});
  for (int i = 1; i <= say.user.length; i++) {
    await tester.enterText(field, say.user.substring(0, i));
    await tester.pump();
    await Future<void>.delayed(
      Duration(milliseconds: say.user[i - 1] == ' ' ? 95 : 60),
    );
  }
  await _settle(tester, 450);
  log('send', <String, Object?>{'text': say.user});
}
