import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/audio/ambient_bed_service.dart';

import '../../../helpers/fake_audio_players.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String asset = 'foley/bed_waves.wav';
  const String url = 'assets/$asset';

  late FakeAudioPlayersPlatform platform;
  late AudioPlayersBedPlayer bed;

  Future<void> settle() => pumpEventQueue();

  setUp(() {
    platform = FakeAudioPlayersPlatform.install();
    bed = AudioPlayersBedPlayer();
  });
  tearDown(() => bed.dispose());

  test('a stop while the player is still being set up wins: the bed of the '
      'place just left never starts', () async {
    final Completer<void> setup = platform.holdSetup();
    unawaited(bed.start(asset, 0.01));
    await settle();

    unawaited(bed.stop());
    await settle();
    setup.complete();
    await settle();

    expect(platform.isPlaying(url), isFalse);
  });

  test('a stop while the loop loads wins', () async {
    final Completer<void> loading = platform.holdSource(url);
    unawaited(bed.start(asset, 0.01));
    await settle();

    unawaited(bed.stop());
    await settle();
    loading.complete();
    await settle();

    expect(platform.isPlaying(url), isFalse);
  });

  test('back in a place just left, its bed plays although the stop has not '
      'been answered yet', () async {
    await bed.start(asset, 0.01);
    final Completer<void> stopping = platform.holdStopReply(url);
    unawaited(bed.stop());
    await settle();

    final Completer<void> loading = platform.holdSource(url);
    unawaited(bed.start(asset, 0.01));
    await settle();
    stopping.complete();
    await settle();
    loading.complete();
    await settle();

    expect(platform.isPlaying(url), isTrue);
  });

  test(
    'the volume asked for while the loop loads is the one it plays at',
    () async {
      final Completer<void> setup = platform.holdSetup();
      unawaited(bed.start(asset, 0.01));
      await settle();
      unawaited(bed.setVolume(0.05));
      await settle();
      setup.complete();
      await settle();

      expect(platform.isPlaying(url), isTrue);
      expect(platform.volumeOf(url), 0.05);
    },
  );
}
