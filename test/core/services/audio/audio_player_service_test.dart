import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/audio/audio_player_service.dart';

import '../../../helpers/fake_audio_players.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioPlayerService.playAsset over speech', () {
    // The avatar's clothes-change whoosh, played while a sentence speaks.
    const String sentence = '/tmp/tts/1794072802474.wav';
    const String whoosh = 'sound_effects/whoosh.wav';
    const String whooshUrl = 'assets/$whoosh';

    late FakeAudioPlayersPlatform platform;
    late AudioPlayerService service;
    late List<void> completions;

    setUp(() {
      platform = FakeAudioPlayersPlatform.install();
      service = AudioPlayerService();
      completions = <void>[];
      service.onPlaybackComplete.listen(completions.add);
    });

    tearDown(() => service.dispose());

    test('leaves the sentence playing', () async {
      await service.play(sentence);

      await service.playAsset(whoosh, volume: 0.3);

      expect(platform.isPlaying(sentence), isTrue);
      expect(platform.isPlaying(whooshUrl), isTrue);
    });

    test('the sentence still reports its end (the TTS queue waits for '
        'it before the next sentence)', () async {
      await service.play(sentence);
      await service.playAsset(whoosh, volume: 0.3);

      await platform.finish(whooshUrl);
      await platform.finish(sentence);

      expect(completions, hasLength(1));
    });

    test('its own end is no sentence completion', () async {
      await service.playAsset(whoosh, volume: 0.3);

      await platform.finish(whooshUrl);

      expect(completions, isEmpty);
    });

    test('its volume never reaches the next sentence', () async {
      await service.playAsset(whoosh, volume: 0.3);

      await service.play(sentence);

      expect(platform.volumeOf(sentence), 1);
    });
  });

  group('AudioPlayerService while a sentence loads', () {
    const String first = '/tmp/tts/1.wav';
    const String second = '/tmp/tts/2.wav';
    const String third = '/tmp/tts/3.wav';

    late FakeAudioPlayersPlatform platform;
    late AudioPlayerService service;

    setUp(() {
      platform = FakeAudioPlayersPlatform.install();
      service = AudioPlayerService();
    });

    tearDown(() => service.dispose());

    test('a stop wins: the sentence never starts', () async {
      final Completer<void> loading = platform.holdSource(first);
      final Future<Duration> play = service.play(first);
      await Future<void>.delayed(Duration.zero);

      await service.stop();
      loading.complete();

      expect(await play, Duration.zero);
      expect(platform.isPlaying(first), isFalse);
    });

    test('a stop wins over a preloaded sentence too', () async {
      await service.play(first);
      await service.preload(second);

      final Future<Duration> play = service.play(second);
      final Future<void> stop = service.stop();
      await Future.wait(<Future<void>>[play, stop]);

      expect(platform.isPlaying(first), isFalse);
      expect(platform.isPlaying(second), isFalse);
    });

    test(
      'a preload replaced by another one no longer counts as ready',
      () async {
        await service.play(first);
        await service.preload(second);
        final Completer<void> loading = platform.holdSource(third);
        final Future<void> preload = service.preload(third);
        await Future<void>.delayed(Duration.zero);

        // The idle player is loading [third]: [second] must be loaded again,
        // not swapped in.
        await service.play(second);
        loading.complete();
        await preload;

        expect(platform.isPlaying(second), isTrue);
        expect(platform.isPlaying(third), isFalse);
      },
    );
  });
}
