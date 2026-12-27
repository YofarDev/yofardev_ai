# The Rive pipeline

The app ships two Rive files, both generated. Never edit a `.riv` by hand. See also [rive/README.md](../rive/README.md), [rive/CONTRACT.md](../rive/CONTRACT.md) (every shared name) and [avatar.md](avatar.md) (runtime).

| File | What | Sources | Build |
| --- | --- | --- | --- |
| `assets/rive/stage.riv` (and `assets/rive/stage/*.webp`) | the places and the avatar | `rive/ghibli/` | `rive/ghibli/build.sh` |
| `assets/rive/ui/ui_kit.riv` | the animated controls | `rive/tools/gen_ui_kit.py` | `./scripts/frive.sh` |

## The stage

`rive/ghibli/build.sh` needs `uv` and `myotion`. It computes the flames, assembles the rig, builds the file and copies the pictures loaded on demand. The painted layers, the modules, how a place is added and what keeps a frame cheap: [rive/ghibli/README.md](../rive/ghibli/README.md).

## UI kit

`./scripts/frive.sh` needs `uv` and the Rive CLI **1.8.x**: later versions watermark local builds or dropped the options it uses, so the script stops on any other version. It fails on a build warning, a name that differs from the contract (`rive/tools/check_contract.py`) or a file over budget (150 KB; 40 KB per poster). Ids are fixed, so the output is deterministic.

`assets/rive/ui/ui_kit.riv` backs the widgets in `lib/core/design/rive/ui_kit.dart`: `ComposerOrb`, `StatusGlow`, `ToolIcon`, `RiveToggle`, `MarkSting`. Each has a Flutter fallback, shown while loading and when the file or artboard is missing.

- Properties go through `RiveVmBinding` (`rive_vm_binding.dart`: typed, skips unchanged values). Colours are view-model writes, so a scene change never recreates a controller.
- Widget tests that mount them call `serveFakeRiveAssets()` (`test/helpers/rive_test_assets.dart`) and `UiKitFile.resetForTest()` in `setUp`.
- The real file is covered by `integration_test/ui_kit_rive_test.dart` (`-d macos`).
- `uv run --with pillow rive/tools/review_ui_kit.py` renders contact sheets and behaviour proofs.

## Sounds

`uv run --with numpy rive/tools/gen_foley.py` writes the synthesised sounds of `assets/foley/` ([voice.md](voice.md)). Its tests: `rive/tools/tests/`.

## Capture harness

`integration_test/film_capture_test.dart` plays one scripted run of the showcase film in the real macOS app. It is not part of `fverify.sh`.

- It uses in-memory preferences, no network, `FakeLlmService`, a canned weather tool, and services injected through `setupServiceLocator(ttsSynthesizer:, tools:, foleyPlayer:)` (null in production). The voice is the app's own.
- **Never add a real LLM call to the harness.**
- A harness that touches secrets must call `FlutterSecureStorage.setMockInitialValues`.

| `--dart-define` | Meaning |
| --- | --- |
| `RUN` | the run (`hello` by default); they are listed in [film/stage/PLAN.md](../film/stage/PLAN.md) |
| `WIN_POS`, `WIN_SIZE` | `x,y` and `width,height` of the window |
| `GRAB_MS`, `PXR` | period and pixel ratio of the in-app grabs used to line up the screen capture |
| `SHOW_OUT` | output folder |

The run prints `FILM_DIR <path>`. The rest of the film: [film/stage/README.md](../film/stage/README.md).

## Performance

- Frame cost per place and tier: `integration_test/frame_cost_test.dart`, with `flutter drive --profile` (the command and its defines are at the top of the file). Run it on an emulator; on the owner's phone only when they ask, built with `--dart-define=PERF_CAPTURE=true`, which installs `fr.yofardev.perf` beside the real app. Never let `flutter drive` pick the id itself.
- `rive/tools/frame_cost_table.py <drive log>` tabulates the result.
- Frame timings of a running app: `scripts/perf/README.md`.

## Pitfalls

| Pitfall | Rule |
| --- | --- |
| Ease per artboard | A key's ease must live in the key's own artboard: Rive resolves `interpolatorId` per artboard and silently drops keys that point elsewhere. |
| Hidden layers | At opacity 0 Rive draws nothing but still computes everything: put what does not show in a solo, and stop its loops. |
| Key decimation | `rml.write()` thins linear key runs within `rml.TOLERANCES`: check renders, not key counts. |
