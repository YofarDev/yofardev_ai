// ftest:isolate
import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/di/service_locator.dart';
import 'package:yofardev_ai/core/models/avatar_scene.dart';
import 'package:yofardev_ai/core/services/audio/ambient_bed_service.dart';
import 'package:yofardev_ai/core/services/audio/audio_player_service.dart';
import 'package:yofardev_ai/core/services/audio/foley_service.dart';

import '../../../helpers/fake_audio_players.dart';

/// The phone locks: the app's real wiring (the service locator and its
/// lifecycle observer) over a fake platform. Nothing may play while it is
/// locked, whatever its state was.
void main() {
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();

  const String waves = 'assets/foley/bed_waves.wav';
  const String thunder = 'assets/foley/thunder_0.wav';
  const String whoosh = 'assets/sound_effects/whoosh.wav';
  const String sentence = '/tmp/tts/1.wav';

  late FakeAudioPlayersPlatform platform;

  void send(List<AppLifecycleState> states) =>
      states.forEach(binding.handleAppLifecycleStateChanged);

  /// What Android sends when the screen locks, then when it unlocks.
  void lock() => send(const <AppLifecycleState>[
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]);
  void unlock() => send(const <AppLifecycleState>[
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]);

  /// Lets the beds ease (real time: the services read the clock).
  Future<void> ease() =>
      Future<void>.delayed(AmbientBedService.ease + AmbientBedService.step * 4);

  setUpAll(() async {
    platform = FakeAudioPlayersPlatform.install();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await setupServiceLocator();
    send(const <AppLifecycleState>[AppLifecycleState.resumed]);
  });

  setUp(() async {
    unlock();
    getIt<AmbientBedService>().setScene(AvatarScene.beach);
    await ease();
  });

  tearDown(() async {
    unlock();
    await getIt<AudioPlayerService>().stop();
    await pumpEventQueue();
  });

  test('the ambience stops, then resumes once, alone', () async {
    expect(platform.playingCount(waves), 1);

    lock();
    await pumpEventQueue();
    expect(platform.playingUrls, isEmpty);

    unlock();
    await ease();
    expect(platform.playingUrls.where((String u) => u == waves), hasLength(1));
  });

  test('a foley sound under way is cut and does not come back', () async {
    getIt<FoleyService>().play('thunder');
    await pumpEventQueue();
    expect(platform.isPlaying(thunder), isTrue);

    lock();
    await pumpEventQueue();
    expect(platform.playingUrls, isEmpty);

    unlock();
    await pumpEventQueue();
    expect(platform.isPlaying(thunder), isFalse);
  });

  test('a foley sound still loading never starts', () async {
    const String chime = 'assets/foley/chime_0.wav';
    final Completer<void> loading = platform.holdSource(chime);
    getIt<FoleyService>().play('chime');
    await pumpEventQueue();

    lock();
    loading.complete();
    await pumpEventQueue();

    expect(platform.playingUrls, isEmpty);
  });

  test('the clothes-change whoosh still loading never starts', () async {
    final Completer<void> loading = platform.holdSource(whoosh);
    unawaited(
      getIt<AudioPlayerService>().playAsset('sound_effects/whoosh.wav'),
    );
    await pumpEventQueue();

    lock();
    loading.complete();
    await pumpEventQueue();

    expect(platform.playingUrls, isEmpty);
  });

  test('the voice pauses, then goes on', () async {
    await getIt<AudioPlayerService>().play(sentence);
    expect(platform.isPlaying(sentence), isTrue);

    lock();
    await pumpEventQueue();
    expect(platform.playingUrls, isEmpty);

    unlock();
    await pumpEventQueue();
    expect(platform.isPlaying(sentence), isTrue);
  });

  test('a sentence still loading waits for the unlock', () async {
    const String next = '/tmp/tts/2.wav';
    final Completer<void> loading = platform.holdSource(next);
    unawaited(getIt<AudioPlayerService>().play(next));
    await pumpEventQueue();

    lock();
    loading.complete();
    await pumpEventQueue();
    expect(platform.playingUrls, isEmpty);

    unlock();
    await pumpEventQueue();
    expect(platform.isPlaying(next), isTrue);
  });
}
