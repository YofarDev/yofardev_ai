import 'package:audioplayers/audioplayers.dart';

/// Every [AudioPlayer] of the app is made here (enforced by
/// `test/core/services/audio/new_audio_player_test.dart`).
///
/// By default a playing [AudioPlayer] asks the platform for its position on
/// every frame. The app never listens to that stream, and on Android those
/// calls queue on the main thread, which also handles touches, the keyboard
/// and the Rive textures. A low-latency player (the foley) never reports that
/// its sound ended there, so it would go on asking for good: after a few
/// footsteps the queue only grew and the app stopped responding.
///
/// `getCurrentPosition()` still works; only `onPositionChanged` is silent.
AudioPlayer newAudioPlayer() => AudioPlayer()..positionUpdater = null;
