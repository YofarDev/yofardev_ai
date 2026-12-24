// ftest:isolate — drives the scheduler's frames by hand: kept away from the
// widget tests, which own that clock.
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/services/audio/new_audio_player.dart';

import '../../../helpers/fake_audio_players.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Position reads over ten frames while [player] plays a sound whose end
  /// is never reported (a low-latency player on Android).
  Future<int> readsWhilePlaying(
    FakeAudioPlayersPlatform platform,
    AudioPlayer player,
  ) async {
    await player.play(AssetSource('step.wav'));
    expect(platform.isPlaying('assets/step.wav'), isTrue);
    platform.positionReads = 0;
    final SchedulerBinding scheduler = SchedulerBinding.instance;
    for (int i = 0; i < 10; i++) {
      scheduler.handleBeginFrame(Duration(milliseconds: 16 * i));
      scheduler.handleDrawFrame();
      // The request leaves the player after the frame.
      await Future<void>.delayed(Duration.zero);
    }
    final int reads = platform.positionReads;
    await player.dispose();
    return reads;
  }

  test('a playing player asks the platform nothing per frame', () async {
    final FakeAudioPlayersPlatform platform =
        FakeAudioPlayersPlatform.install();

    // The package's default, which this factory exists to turn off.
    expect(
      await readsWhilePlaying(platform, AudioPlayer()),
      greaterThanOrEqualTo(10),
    );
    expect(await readsWhilePlaying(platform, newAudioPlayer()), 0);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('the app makes its players only through newAudioPlayer', () {
    final RegExp made = RegExp(r'(?<!\w)AudioPlayer\(');
    final List<String> offenders = <String>[
      for (final FileSystemEntity f in Directory(
        'lib',
      ).listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('new_audio_player.dart') &&
            made.hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
