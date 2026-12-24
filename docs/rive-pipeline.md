# The Rive pipeline

Every `.riv` in `assets/rive/` is generated from Python sources in `rive/tools/` with the Rive CLI. Never edit a `.riv` by hand. See also [rive/README.md](../rive/README.md), [rive/CONTRACT.md](../rive/CONTRACT.md) (the single source of truth for every name) and [avatar.md](avatar.md) (runtime).

## Build

```bash
./scripts/frive.sh              # avatar, every scene, UI kit, journeys, posters, checks, gates
./scripts/frive.sh campfire     # avatar + UI kit + journeys + the named scenes (and their posters)
```

Needs `uv` and the Rive CLI **1.8.x**, pinned through the `~/.rive/bin/rive` shim: 1.9+ watermarks local builds until a `rive push` bind, and pre-1.9 binaries block themselves on a newer manifest. Generators use fixed seeds and ids, so the output is deterministic.

The script fails on any build warning, a name that differs from the contract (`rive/tools/check_contract.py`), or a file over budget:

| File | Budget |
| --- | --- |
| `avatar.riv` | 600 KB |
| each scene | 400 KB |
| `ui/ui_kit.riv` | 150 KB |
| `journeys/journey.riv` | 160 KB |
| each poster | 40 KB |

## Generators

| Module (in `rive/tools/`) | Owns |
| --- | --- |
| `gen_avatar.py`, `avatar_kit.py` | the avatar |
| `arm_rig.py` | arm bones, skinned sleeves, IK |
| `hand_rig.py` | digit pivots, `HAND_POSE_DRIVERS` |
| `face_rig.py`, `head_turn.py` | face, lids, 3/4 head turn |
| `avatar_light.py`, `avatar_tablet.py` | avatar light, tablet |
| `jacket_art.py` | the jacket (avatar and journeys) |
| `wardrobe_art.py`, `wardrobe_dedupe.py` | wardrobe art and dedupe |
| `gen_scenes.py`, `scene_art.py` | scene builder (`SCENE_BUILDERS`, `DIORAMAS`) and the older scenes |
| `scene_cafe.py`, `scene_rooftop.py`, `scene_mountain_hut.py`, `scene_forest_cabin.py`, `scene_train.py`, `scene_library.py` | one scene each |
| `scene_npc.py` | shared NPC kit |
| `world_kit.py` | drags (`DRAGS`, parsed from the contract's drag table), `moon_rig`, `festive_lights`, `trail_dots`, `tier_gate` |
| `gen_journeys.py` | the thresholds (`journey.riv`) |
| `gen_ui_kit.py` | the UI kit |
| `gen_posters.py` | scene posters |
| `gen_foley.py` | sounds in `assets/foley/` ([voice.md](voice.md)) |
| `gen_head.py` | the standalone 2.5D head (`rive/head/`) |
| `art_bible.py` | art constants and the per-scene light rigs (`SCENES`) |
| `rml.py`, `rig_dsl.py`, `motion_synth.py` | RML builder, rig DSL, motion keys |

### Scene modules

- Each later scene module is registered lazily in `gen_scenes.SCENE_BUILDERS` and exports `BINDS` (contract v12 members it binds), `REVIEW` (its review config) and, where relevant, `BINDS14` (v14 members) and `TIER_GATES`. The review tools and `check_contract.py` read these, so adding a scene never edits the shared tools.
- The older scenes declare their binds in `gen_scenes.V12_BINDS`. `scene_art.refine_scene` knows only the four original scenes (livingRoom, campfire, beach, deepSpace); the newer modules skip it.
- Every scene registers a `DioramaSpec` (plane table by element root name, emissive roots, fog veils, a light hook) in `gen_scenes.DIORAMAS`. `Scene.write` moves the `Hit_*` zones into their planes, runs `diorama()` and fits every non-emissive colour (`fit_colour`), so each scene lints clean (`check_contract.py` runs the lint).
- `world_kit.tier_gate` hides each scene's `TIER_GATES` names (high: half of the dense effects; low: also ambient loops, fog veils to one fill).

## Id ranges

Ids are stable: new elements mint from a new range so no older id moves. Each document (the avatar, each scene, the journeys) has its own id space. Never reuse or renumber a range.

| Document | Constant | Start | For |
| --- | --- | --- | --- |
| avatar | `head_turn.ID_START` | 900000 | head turn |
| avatar | `face_rig.ID_START` | 950000 | face rig |
| avatar | `face_rig.LID_ID_START` | 960000 | lid rig, side numbers |
| avatar | `arm_rig.ARM_ID_START` | 970000 | arm skeleton |
| avatar | `avatar_kit.M4_ID_START` | 980000 | light and related |
| avatar | `avatar_kit.R2_ID_START` | 990000 | art review additions |
| avatar | `avatar_kit.M5_ID_START` | 1000000 | new avatar elements |
| avatar | `avatar_kit.M8_ID_START` | 1100000 | hands, jacket |
| avatar | `avatar_kit.M8_ARM_ID_START` | 1150000 | arm-rig ids of that range |
| avatar | `avatar_kit.M10_ID_START` | 1200000 | wardrobe v13 |
| avatar | `avatar_kit.M10_TINT_ID_START` | 1210000 | tint fills, `topTint` / `hatTint`, `MouthAnchor` |
| avatar | `avatar_kit.M10_SIG_ID_START` | 1220000 | costume signatures |
| avatar | `avatar_kit.M10_SIG_ARM_ID_START` | 1235000 | their arm keys |
| avatar | `avatar_tablet.READING_ID_START` | 1300000 | tablet motion keys |
| avatar | `avatar_tablet.GRIP_ID_START` | 1320000 | tablet hands, draw rules, paint keys |
| scene (module) | `M12_ID_START` in `scene_npc.py`, `scene_library.py`, `scene_mountain_hut.py` | 880000 | module-owned polish |
| scene | `gen_scenes.M12_ID_START` | 890000 | shared `SceneFront` eases |
| scene | `gen_scenes.M11_ID_START` | 900000 | contract v14 |
| scene | `gen_scenes.M10_ID_START` | 910000 | contract v13 |
| scene | `gen_scenes.M9_ID_START` | 920000 | contract v12, older scenes |
| scene | `gen_scenes.M8_ID_START` | 930000 | NPCs, fog |
| scene | `gen_scenes.M7_ID_START` | 940000 | time of day |
| scene | `gen_scenes.M6_ID_START` | 950000 | `SceneFront` |
| scene | `gen_scenes.M5_ID_START` | 970000 | dioramas, rain |
| scene | `gen_scenes.M4_ID_START` | 980000 | light |
| scene | `gen_scenes.DIORAMA_ID_START` | 990000 | diorama planes |
| journeys | `gen_journeys.M8_ID_START` | 5000 | jacket hook |
| journeys | `gen_journeys.V15_ID_START` | 6000 | the book (older door ids stay unused) |
| journeys | `gen_journeys.V16_ID_START` | 30000 | path, portal, rocket, book details (`book_polish`) |
| rig DSL | `rig_dsl.SKELETON_ID_BASE` | 2000000 | skeletons, above every sequential range |

## Wardrobe dedupe

After the avatar is built, `wardrobe_dedupe.py` keeps one sleeve set per sleeve kind and one shared hand (`Skin_shared`). Each outfit's paint, opacity and seam thickness are keyed in its `top_*` or `costume_*` clip (the hand's paint in every costume clip, `costume_none` included). The pass refuses to merge copies that differ in anything else.

The gate is visual identity, 277 cases:

```bash
uv run --with pillow --with numpy rive/tools/review_wardrobe_identity.py
```

Tints: `topTint` / `hatTint` colours are bound to a second color-blend (27) `Tint` fill on the shapes listed in `TOP_TINTED`, `SLEEVE_TINTED` and `HAT_TINTED` (`gen_avatar.py`). Never ink, prints, skin or costumes.

## Art constraints with gates

- 3/4 face outline at yaw ±1 (`head_turn.py`, `fair_contour`): convex, largest turn ≤ 1.25 × the rest outline's, `SECTION_BACK_N` ≤ 2.6, `FAR_FLAT` ≤ 0.2. Gate: `rive/tools/tests/test_head_fairing.py`.
- The campfire key tints the cheek: `KeyCheekTint` (multiply, × `lightFlicker`).

## Gates

`frive.sh` ends with `rive/tools/rive_gates.py`. Any line with the word FAIL fails the script.

| Gate | Script (`--gates-only`) | Rough time |
| --- | --- | --- |
| parallax, plane travel, pointer proofs, rain, front layer | `review_diorama.py <sceneId>` | ~2 min per scene |
| time of day | `review_time.py` | ~10 s per scene |
| tier bench | `rive_bench.py` | ~35 s per scene |
| journey thresholds | `review_journey.py` | ~40 s |
| tablet and newspaper props | `motion_review.py` | ~23 min |

| `FRIVE_GATES` | Effect |
| --- | --- |
| unset | all but the prop gates |
| `all` | adds the prop gates: run after any avatar prop or gesture change |
| `0` | skips the gates |

## Review tools

All run with `uv run` (add `--with pillow --with numpy` where the script asks).

| Script | Checks |
| --- | --- |
| `review_diorama.py <sceneId> [before.webp]` | a diorama scene (`review_campfire.py` is an alias) |
| `review_face.py` | face and speech traces |
| `review_hands.py` | hands and gestures |
| `review_head.py`, `review_avatar_turn.py` | head turn |
| `ik_check.py`, `motion_review.py`, `motion_metrics.py` | runtime IK, prop motion, pixel motion metrics |
| `review_npc.py` | NPCs and fog |
| `review_jacket_tablet.py` | jacket handoff, weather card |
| `review_time.py`, `review_journey.py` | time of day, thresholds |
| `review_tiers.py` | tiers and seasons |
| `review_world.py` | every scene at ultra and low, contact sheets |
| `review_wardrobe_identity.py`, `review_wardrobe_v13.py`, `wardrobe_review.py` | wardrobe |
| `review_m10_notes.py` | cafe, spin, beach, rooftop fixes |
| `review.py`, `sheet.py`, `review_ui_kit.py` | general loop checks, contact sheets, UI kit |

Python tests for the generators are in `rive/tools/tests/`.

## UI kit

`assets/rive/ui/ui_kit.riv` backs the widgets in `lib/core/design/rive/ui_kit.dart`: `ComposerOrb`, `StatusGlow`, `ToolIcon`, `RiveToggle`, `MarkSting`. Each has a Flutter fallback, shown while loading and when the file or artboard is missing.

- Properties go through `RiveVmBinding` (`rive_vm_binding.dart`: typed, skips unchanged values). Colours are view-model writes, so a scene change never recreates a controller.
- Widget tests that mount them call `serveFakeRiveAssets()` (`test/helpers/rive_test_assets.dart`) and `UiKitFile.resetForTest()` in `setUp`.
- The real file is covered by `integration_test/ui_kit_rive_test.dart` (`-d macos`).

## Capture harness

`integration_test/wow_capture_test.dart` films scripted scenarios from the running macOS app. It is not part of `fverify.sh`.

- It uses in-memory preferences, no network, the debug `FakeLlmService` (tool rounds through `FakeLlmResponse.toolCalls`; no title call while a script plays), canned weather and news tools, and injected services through `setupServiceLocator(ttsSynthesizer:, tools:, foleyPlayer:)` (null in production). Foley is logged.
- **Never add a real LLM call to the harness.**
- A harness that touches secrets must call `FlutterSecureStorage.setMockInitialValues`.

| `--dart-define` | Values |
| --- | --- |
| `WOW` | `wow1` (default), `wow2`, `wow3`, `npc`, `tour`, `scene`, `pairs` (all 90 journeys), `tour7` (December, full moon), `wardrobe`, `persona`, `caption`, `film_*` |
| `SCENE` | scene id, with `WOW=scene` |
| `TIER` | `ultra` / `low` (wow1 is then pinned to 22:00) |
| `VOICE` | `say` (default, `SayTtsSynthesizer`, macOS `say`) or `phonon` (`PhononCaptureSynthesizer`) |
| `CAPTURE` | `false` to run without grabbing frames |

The run prints `WOW_DIR <path>`. Assemble with:

```bash
uv run --with pillow --with numpy rive/tools/wow_capture.py <WOW_DIR> <out dir>
```

It writes beats, gates, and MP4 with sound (plus a GIF for some scripts; `wardrobe`, `persona`, `caption` give a contact sheet and one short MP4). The journey gates assert family `book`. `rive/tools/wow_compare.py` writes then-vs-now sheets. The showcase film reuses the harness: [film/README.md](../film/README.md).

`integration_test/front_splash_test.dart` (macOS) checks the `SceneFront` splashes in in-app grabs.

## Performance

- CLI bench: `uv run rive/tools/rive_bench.py [sceneId ...]`. Gates: low render p95 ≤ 0.8 × ultra, high ≤ 1.02 × ultra, best run, load-aware. A failing scene is measured again after the load wait and fails only if it fails twice. Output goes to `--out` (default `rive/review/m12/perf/`).
- Frame cost per scene × tier: `integration_test/frame_cost_test.dart`, with `flutter drive --profile -d <emulator>` (the owner's phone only when they ask: build with `--dart-define=PERF_CAPTURE=true`, which installs `fr.yofardev.perf` beside the real app, and never let `flutter drive` pick the id itself). Defines: `TIERS`, `SECONDS`, `PHASE=battery`, `SCENES` (narrow the run), `REPS` (alternate dry and rain passes; compare medians within one run). `rive/tools/frame_cost_table.py <drive log>` tabulates it.
- Steps for device runs: `rive/review/m11/device/README.md`.
- The front layer (a second Rive render target) stays on at high and ultra. Its emulator cost is intermittent; a run on the owner's phone decides (`rive/review/m12/device/README.md` § 1b).
- Frame timings of a running app: `scripts/perf/README.md`.

## Pitfalls

| Pitfall | Rule |
| --- | --- |
| Ease per artboard | A key's ease must live in the key's own artboard: Rive resolves `interpolatorId` per artboard and silently drops keys that point elsewhere. `Scene._own_eases` copies them (`Scene.d12`; module eases through `scene_npc.own_m12`), and a pytest checks every artboard. |
| NPC drawing copies | They switch on their own 0 ms layer (`scene_npc.draw_layer` → `NpcDraw` / `Npc2Draw`) while poses blend 200 ms on `Npc`. Never key a copy's opacity in a pose animation: it ghosts through the blend. |
| Key decimation | `rml.write()` thins linear key runs within `rml.TOLERANCES` in every generator. New baked animation is thinned automatically: check renders, not key counts. |
| Hand poses | Pose the digit drivers, never copy geometry per hand skin × side (about 21 KB each). |
| Id ranges | Mint new elements from a new range (table above). |

## Evidence index

Each folder has a `README.md`.

| Path | Topic |
| --- | --- |
| `rive/review/m4/` | light, presence, props |
| `rive/review/m5/` | dioramas, rain, 3/4 face |
| `rive/review/m6/` | weather in front, captures, gates |
| `rive/review/m7/` | camera, journeys, world clock |
| `rive/review/m8/` | hands, jacket, NPCs, foley, fog |
| `rive/review/m9/` | scenes, drags, sky calendar |
| `rive/review/m10/` | wardrobe, personas, captions |
| `rive/review/m11/` | more scenes, tiers, seasons, accessibility |
| `rive/review/m12/` | polish, final gates, final report |
| `rive/review/book-threshold/` | the pop-up book |
| `rive/review/thresholds-v16/` | portal, path, rocket |
| `rive/review/avatar-inside/` | the avatar passage |
