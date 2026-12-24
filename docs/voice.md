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

`ChatTtsCubit` announces each sentence 350 ms early (`SpeechPrerollEvent`, with its onset viseme) so the avatar can take a breath, and waits that out before playing. A user interruption is `TtsPlaybackService.interrupt()`, not `stop()`. Face animation: [avatar.md](avatar.md#face-and-speech-performance).

## Costume voice effects

- `lib/core/services/audio/voice_fx/` (`VoiceFx`): pure Dart, duration-preserving. Batman, RoboCop and Singularity, picked by `AvatarCostume.voiceEffect`. Tuning constants are at the top of `voice_fx.dart`.
- To hear a change, `tool/voice_samples_test.dart` speaks one sentence with the real voice and writes it dry and with every effect.
- `VoiceEffectsService` writes `<name>_fx.wav` next to the dry WAV. Speech analysis reads the dry WAV (`TtsQueueService.peekAnalysisPath`).

## Foley and haptics

- The avatar file emits `foley` events (`kind`: step, cloth, click, paper) from timeline `KeyFrameCallback` keys.
- `FoleyService` plays them, plus `bell` and haptics for scene drags.
- Foley and beds follow the sound-effects setting (`SoundEffectsSetting`).
- The WAVs in `assets/foley/` are generated: `uv run --with numpy rive/tools/gen_foley.py`.

## Ambient beds

`AmbientBedService` runs seven loops: crackle, crickets, city, train, tunnel, rain, wind (`assets/foley/bed_*.wav`). Beds duck while the avatar speaks.

- Wind volume: the scene's base × (0.5 + 0.5 × wind). `wind` comes from the weather report (`wind.speed` / 12).
- A `gust` swells the wind to 1.5 × the base for 2 s.

## Audio players

Create players with `newAudioPlayer()` (`lib/core/services/audio/new_audio_player.dart`), never `AudioPlayer()`; a test scans `lib/`. `audioplayers` asks the platform for the position on every frame of every playing player, and Android's low-latency players never report their end, so a few foley sounds once flooded the main thread until the app froze. `getCurrentPosition()` still works; `onPositionChanged` stays silent.

## Speech input

`SpeechInputService` (`lib/core/services/speech/`) asks for the microphone on the first mic tap, never at launch. A denied or unavailable mic shows a toast. Where speech-to-text is unsupported (`isSupported` false; only Android, iOS and Windows support it), the idle orb focuses the text field. Home receives the service by constructor from `app_router.dart`.
