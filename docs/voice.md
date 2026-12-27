# Voice and sound

## Phonon TTS

The voice is Phonon 40M multilingual (`phonon_flutter`, `PhononModel.multilingual40m`), run on device from weights bundled in the app. The app never downloads them at runtime.

| Language | Voice | Voice id |
| --- | --- | --- |
| `en` | Trevor | `0zLApsZfVLLNaEGl` |
| `fr` | Marius | `biuhvu17TxVKOcyy` |

- `PhononTtsDatasource` picks the voice; any other language throws `TtsLanguageUnsupportedException` and the reply stays text-only.
- `PhononTtsEngine` is the injectable seam over `PhononTTS`. `PhononTtsDatasource` implements `TtsSynthesizer` and writes WAVs to `TtsScratchFiles`.
- There is no fallback synthesizer: while the engine is not ready, speech stays text-only.
- Scripted captures use `SayTtsSynthesizer` (`VOICE=say`) or `PhononCaptureSynthesizer` (`VOICE=phonon`), both in `integration_test/support/`.

## Getting the weights

The weights are not in git. Run `scripts/fphonon.sh` once per checkout, before building. Without them the app builds and runs, and stays text-only.

| Way | What happens |
| --- | --- |
| `./scripts/fphonon.sh` | Downloads the pinned Android / Linux checkpoint and voices from Hugging Face and checks SHA-256. The model is gated: accept its terms on its Hugging Face page, then set `HF_TOKEN` (or `hf auth login`). `HF_ENDPOINT` selects a mirror. |
| `PHONON_MODELS=<folder> ./scripts/fphonon.sh` (or `git config phonon.models <folder>`) | Copies from a local folder first (files it lacks are downloaded), including the Core ML bundle iOS and macOS need. |
| `./scripts/fphonon.sh --check` | Verifies what is installed; changes nothing. |

The local folder holds the two Hugging Face repositories, `phonon-40m-multilingual/` and `phonon-voices/`, and for iOS and macOS the exported bundle, `coreml-40m-multilingual/`. Files already installed with the right SHA-256 are kept.

| Asset folder | Platforms | Content |
| --- | --- | --- |
| `assets/phonon/` | Android, Linux | q8 checkpoint and `voices/` |
| `assets/phonon_coreml/` | iOS, macOS | Core ML bundle; its voices are rebuilt for Trevor and Marius only by `scripts/phonon_coreml_voice.py` |

The Core ML bundle has to be exported on a Mac (with Rust) using `scripts/export_coreml.sh` from the `phonon_flutter` package; run that package's `scripts/build_native.sh` first. Do not bundle the `.mlmodelc` folders an export or an earlier run leaves behind.

Platform minimums: Android API 24+, iOS 18+, macOS 15+. Android builds only `arm64-v8a` and `x86_64`; its Gradle file sets Java 17 and the ABI filters. The iOS and macOS Podfiles set the minimum versions.

## Install states

`PhononTtsService` (a `TtsEngineStatusService`) installs the model from the app's assets into app support and loads it. `install()` is idempotent and never throws.

- `BundledPhononModelInstaller` copies the checkpoint (byte sizes checked; missing assets throw `PhononAssetsMissing`) or resolves `PhononModelManager.coreMLPath`.
- States (`TtsEngineStatus`): `notInstalled` → `extracting` → `loading` → `ready`, or `failed`.
- The status shows in Settings (`TtsVoiceStatusTile`) and on Home (`StageVoiceNotice`).

## Visemes and alignment

- `SpeechAnalyzer` reads the TTS WAV and aligns visemes to the sentence text.
- `TextPhonemizer` uses rule-based English and French grapheme-to-phoneme (`lib/core/services/audio/g2p/`).
- If the alignment cost exceeds `maxAlignCost`, it falls back to the audio classifier.
- Phonon exposes no phoneme timings, so the same analysis runs on its WAVs.

## Preroll

`ChatTtsCubit` announces each sentence 350 ms early (`SpeechPrerollEvent`, with its onset viseme) so the avatar can take a breath, and waits that out before playing. Sending a message stops the reply before it, written or spoken. A user interruption is `TtsPlaybackService.interrupt()`, not `stop()`. Face animation: [avatar.md](avatar.md#face-and-speech-performance).

## Costume voice effects

- `lib/core/services/audio/voice_fx/` (`VoiceFx`): pure Dart, duration-preserving. Batman, RoboCop and Singularity, picked by `AvatarCostume.voiceEffect`. Tuning constants are at the top of `voice_fx.dart`.
- To hear a change, `tool/voice_samples_test.dart` speaks one sentence with the real voice and writes it dry and with every effect.
- `VoiceEffectsService` writes `<name>_fx.wav` next to the dry WAV. Speech analysis reads the dry WAV (`TtsQueueService.peekAnalysisPath`).
- `TtsScratchFiles` deletes both after playback. Its sweep clears what an earlier run left; it spares the files of this run that still wait to be played, however old.

## Foley and haptics

- The avatar file emits `foley` events (`kind`: step, cloth, click, paper) from timeline `KeyFrameCallback` keys.
- `FoleyService` plays them, plus `bell` and haptics for scene drags.
- A tap on the avatar plays `assets/sound_effects/` (head: uwu, body: whoosh; `PropReactionService`) through `AudioPlayerService.playAsset`. The stage plays the sounds of its own props.
- Foley, beds and `playAsset` (those taps, the clothes-change whoosh) follow the sound-effects setting (`SoundEffectsSetting`): switched off, it cuts what is playing.
- When the place changes, the sounds it had started fade with its beds (`FoleyService.leavePlace`); the avatar's own (`_avatarKinds`) go on.
- The WAVs in `assets/foley/` are generated by `uv run --with numpy rive/tools/gen_foley.py`, except those of the Ghibli stage, mixed by the scripts in `rive/ghibli/sounds/`.

## Ambient beds

`AmbientBedService` runs the loops `assets/foley/bed_*.wav`: crackle, crickets, city, train, tunnel, wind, and one per newer place (`placeBeds`: library, café, waves for the beach, forest, ship, greenhouse). Only the beds of the place on screen play. Beds duck while the avatar speaks.

- Wind volume: the scene's base × (0.5 + 0.5 × wind). `wind` comes from the weather report (`wind.speed` / 12).
- A `gust` swells the wind to 1.5 × the base for 2 s.

## Locking the phone

A locked phone sends `inactive`, `hidden`, `paused`; coming back sends `hidden`, `inactive`, `resumed`. `WorldLifecycleObserver` (wired in `service_locator.dart`) acts from `hidden` on:

- beds stop, and the ones of the place on screen start again on return;
- foley and the whoosh are cut for good;
- the voice and the mouth hold where they are and go on (`AudioPlayerService.setPaused`, `TtsPlaybackService.setPaused`; phones only, a hidden desktop window still speaks). The completion watch of `ChatTtsCubit` waits meanwhile.

A new source of sound must be wired there. `test/core/services/audio/app_lock_sound_test.dart` runs the real wiring and fails if anything still plays.

## Audio players

Starting a sound takes several platform calls, and a stop can arrive between two of them. `AudioPlayer.play()` undoes a `stop()` that came before it, so never put an `await` between the decision to play and `play()`: use `setSource`, look again whether the sound is still wanted, then `resume()` (`AudioPlayersBedPlayer`, `AudioPlayersFoleyPlayer`, `AudioPlayerService`).

Create players with `newAudioPlayer()` (`lib/core/services/audio/new_audio_player.dart`), never `AudioPlayer()`; a test scans `lib/`. `audioplayers` asks the platform for the position on every frame of every playing player, and Android's low-latency players never report their end, so a few foley sounds once flooded the main thread until the app froze. `getCurrentPosition()` still works; `onPositionChanged` stays silent.

## Speech input

`SpeechInputService` (`lib/core/services/speech/`) asks for the microphone on the first mic tap, never at launch. A denied or unavailable mic shows a toast. Where speech-to-text is unsupported (`isSupported` false; only Android, iOS and Windows support it), the idle orb focuses the text field. Home receives the service by constructor from `app_router.dart`.
