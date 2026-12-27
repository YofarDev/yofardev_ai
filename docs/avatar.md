# The avatar and the stage at runtime

How the app drives the drawn stage: the place and the avatar. Names shared with the `.riv` file are defined in [rive/CONTRACT.md](../rive/CONTRACT.md); the Dart mirror is `lib/features/avatar/presentation/rive/ghibli_stage_contract.dart`. How the files are built: [rive-pipeline.md](rive-pipeline.md).

## Contents

[The Ghibli stage](#the-ghibli-stage-contract-v27) ·
[Basics](#basics) ·
[Home stage](#home-stage) ·
[Scene colours and theme](#scene-colours-and-theme) ·
[Face and speech](#face-and-speech-performance) ·
[Presence and idle](#presence-and-idle) ·
[Personas](#personas) ·
[Captions](#captions) ·
[Camera](#camera) ·
[World](#world-clock-weather-and-seasons) ·
[Quality tiers](#quality-tiers) ·
[Accessibility](#accessibility) ·
[UI lab](#ui-lab-debug-builds)

## The Ghibli stage (contract v27)

- One file, `assets/rive/stage.riv`, holds the place **and** the avatar (832 x 1248, `Fit.cover`). Sources and build: [rive/ghibli/README.md](../rive/ghibli/README.md). Reasons and light values: [the design](superpowers/specs/2026-12-24-ghibli-stage-design.md).
- The file has no logic. `StageLife` (`avatar/domain/services/stage_life/`, pure Dart) computes every number of a frame; `RiveStageView` writes them, maps touches and reports the mouth.
- All ten places are drawn. Offer `AvatarScene.drawn` only; `scene.onStage` turns any other stored scene into the campfire.
- Rooftop and workshop were removed: `sceneFromStoredBackground` opens a chat stored there in the living room or on the beach. Read a stored scene through it (`StoredSceneConverter` in models), never `byName`.
- The small living details (birds, drops, dust, breathing leaves…) are loops inside the file (`rive/ghibli/modules/88_details.py`), the one exception to "no logic": `StageLife` only writes `vivant`, 0 under reduced motion. `CostumeLife` times the glints: `lunettes_reflet` on the glasses, `tenue_reflet` on RoboCop's chest and Batman's emblem. Every animal, object and drop among them is a painted drawing played picture by picture (`details_prep.py`, `dessins.py`), never a shape written in code.
- A change of place is a cross-fade in the file. DI passes `thresholdJourneys: false` to `AvatarCubit` (its journey code is a leftover of the older stage); the hold ends at `onSceneShown`.
- Inline directions in a reply's `message` fire at the start of each spoken sentence, or as the sentence arrives in text mode. For example, `[scene:library] Come in. [s:lightning][mood:surprised] Did you see that? [costume:singularity] Listen to my voice. [costume:none][scene:campfire] Back home.` Use one place, costume and mood per sentence. The last of each wins. Gestures still use `[g:wave]`.
- Playback saves only the changes it reaches, in the chat that asked for them. Inline directions override the matching top-level JSON fields, and stored messages omit the tags. A costume named in the text gives its voice to the sentences that follow, before it shows. The default prompts invite improvised tours for “Show me what you can do”.
- Gestures: `wave` is drawn; `nod`, `headshake`, `think`, `laugh` are head moves. Any other ends at once, and all of them answer `gesture_done`.
- When nobody speaks to it, the avatar has at the campfire its first idle life (`AvatarLife`), and everywhere else a calm one, listed place by place in `placeLooks` (`stage_life/place_looks.dart`): the library (shelves, clock, lamp, user), the living room (cat, moth at the lamp, window, user, or lost in thought), the beach (horizon, sun on its face with its eyes shut, gull, clouds, user), the forest cabin (squirrel, leaves, grass, listening with its eyes shut, user), the café (street, counter, sleeping cat, coffee machine, user), the train (landscape, birds, rocked with its eyes shut, user), the mountain hut (fire, falling snow, warmth with its eyes shut, kettle, user), the ship (planet, standing by, fern, lamp chain, user) and the greenhouse (big leaf, mist with its eyes shut, basin, moth, user): few, long looks, no yawn, pout or raised brows, a sigh every three to six minutes. There the stage also ignores the idle ladder's glances (`HeadTarget.idle`); tools, typing, speech and touches still lead the head.
- In the library the avatar reacts to the storm (`stage_life/storm_reaction.dart`). `LibraryLife` announces each flash (`StageLifeEvent.lightning`) with the wait to its thunder (`thunderWait`): the avatar looks up, braces just before the clap, shuts its eyes at it, looks at the user and breathes out. Strikes close together get a glance, then a blink; a clap less than a second after the flash always gets everything. A finger, a touch, speech or a held head comes first, a mood keeps its mouth and brows, and reduced motion has no flash, so no reaction.
- In the living room, after about a minute and then every two to four, the avatar blinks slowly at the cat (`stage_life/cat_greeting.dart`). `catWatched` on the frame keeps the cat awake to see it; three times out of four it answers (`catAnswers`: eyes shut, an ear twitches). Speech, a finger, a held head or a mood comes first. A reaction holds the face through a `FacePose`.
- At the beach it breathes with the waves (`tide` on the frame) instead of sighing, and follows the gull's flight with its eyes, then its head. Seven big waves out of ten (`StageLifeEvent.bigWave`) get a silent "oh" and a squint, at least 40 s apart (`stage_life/wave_reaction.dart`). After about a minute, then every two to four, it stares at the gull (`stage_life/staring_contest.dart`). Two times out of three the gull gives up and flies off (it stays on its post under reduced motion); otherwise the avatar blinks first, the gull calls, and the avatar looks away whistling. The contest speaks to `BeachLife` through `GullCue` on the frame. Speech, a finger or a held head comes first, and a mood allows no contest.
- At the forest cabin (`stage_life/forest_reactions.dart`) it freezes and holds its breath when the squirrel turns towards it, then breathes out; it listens to the birds with its eyes shut, then finds and follows them. When the squirrel is touched it looks for it all around, and says a silent "oh" when it comes back; the touch sets no mood, which would stay until the next message and pause all this. After about a minute, then every two and a half to four and a half, it plays with a leaf: three times out of four it blows it back up, otherwise it blows too late. `ForestLife` leads that leaf (`LeafCue` and `leaf` on the frame): the last of the eleven, golden and larger, never used for the ordinary fall. No leaf game under reduced motion. Speech, a finger, a held head or a mood comes first.
- The next five places share one engine, `stage_life/place_reactions.dart`: a reaction is a list of `Beat`s (the face from one moment to the next), started by what the place's life writes on the frame just before (`Edge`) and rationed by a `Chance` (a share and a rest). A beat can bend the mouth and tilt the brows, follow what moves, hold the breath or the blink. Speech, a finger, a held head or a mood comes first, and what began meanwhile does not count later.
- In the café (`cafe_reactions.dart`) it watches people pass in the street and greets one it knows, sometimes by mistake. The coffee machine makes it wait for its coffee, smell it and blow on it; if the cup goes cold it is sorry, even in the middle of watching the street. The machine sets no mood, which would cover this.
- In the train (`train_reactions.dart`) each tunnel pops its ears; seven times out of ten, with the curtains open, it then looks at its teeth in the dark window and is caught by the user, or is pleased with itself.
- In the mountain hut (`hut_reactions.dart`) it turns to the snow a gust throws at the window and to the rattling kettle (a touch on either always counts; the kettle sets no mood). After about a minute, then every three to five, the warmth makes it nod off: it wakes with a start, or one time out of four sleeps a little.
- In the ship (`ship_reactions.dart`) it answers the radio with two nods, follows the shuttle and salutes it, watches the sun come up, and glances at a meteor or makes a wish on it, sometimes too late.
- In the greenhouse (`greenhouse_reactions.dart`) it keeps still for the butterfly and sees it off, glances at a drop falling into the basin, and turns to the basin when it is stirred. After about a minute, then every three to five, the pollen makes it sneeze (a puff on the frame's `wind`), or almost.
- The idle ladder's tablet (after 2 and 10 minutes of silence) is not drawn: DI passes `idleProps: false` to `PerformanceDirector`, so neither the head nor the camera goes to it and the idle life goes on.
- Moods: `MoodFace` (`stage_life/mood_life.dart`) is the table, one face per `AvatarMood`: brows and their tilt, eyelids, eyes, head, corners of the mouth, silent mouth. `MoodLife` eases from one to the next. In speech the mouth's shape, the head and the eyes belong to the speech; corners, brows and eyelids stay the mood's. A finger leads the head and the eyes. No yawn, pout or raised brows over a mood. Of the action units below, only `FacePerformer.browBeat` is drawn: it is added to the brows.
- Touches at the campfire: the fire flares, a rub stirs the embers, the owl turns its head and hoots. The avatar reacts to both.
- In the mountain hut (`HutLife`), the fire flares, the kettle swings and lets out steam, and the window calls a gust: snow outside, a draught on the flame. The LLM can call `flare` and `gust` there. On a phone the place slides to show its hearth: `cadreFor(size, place)`.
- In the spaceship (`ShipLife`), the sun rises over the planet every 55 to 110 s and lights the avatar; a touch on the horizon calls it, a touch on the sky a meteor. `warp` rushes the stars. With reduced motion only a touch brings the sun, and it holds still.
- Touches in the living room: the lamp goes on or off (so do the `lightsOn` and `lightsOff` events) and the light on the avatar follows; the cat purrs. The lamp keeps its state when the place changes, not when the app restarts.
- In the train (`TrainLife`), a touch on either curtain, or anywhere on the drawn curtains, closes or opens them, and the light on the avatar follows. The curtains keep their state when the place changes, not when the app restarts.
- The train's tunnel comes by itself (50 to 110 s after boarding, then every 150 to 330 s, about ten seconds long), never from a touch or the LLM. `RiveStageView.onTunnel` tells `AmbientBedService.setTunnel` to close the sound in. With reduced motion there is no tunnel and the landscape goes by at 8 % of its speed. Tests and captures start one with `StageLife.startTunnel()`.
- The six newest places each have a class in `stage_life/` (`LibraryLife`, `CafeLife`, `BeachLife`, `ForestLife`, `ShipLife`, `GreenhouseLife`), a `CoveringLife`: it writes its own numbers, gives its light and answers its touches. What each does: [the design](superpowers/specs/2026-12-24-ghibli-stage-design.md#what-is-on-screen). Touch zones: `RiveStageView.zones`.
- Their pictures are not in the file: `StagePictures` loads them from `assets/rive/stage/` when the place is wanted and frees them once it has left the screen. The cross-fade waits for them.
- What does not show must not be computed, it is most of the frame cost: a hidden place writes no numbers (its `CoveringLife` stops; the view skips `feu_*` and `hibou_*` when `bgFeu` is 0) and its own loops stop ([how](../rive/ghibli/README.md)).
- To add a place: a module in `rive/ghibli/modules/`, a `CoveringLife` in `StageLife`, its touch zones, its sound bed, its look and lamps in `core/design/`, its words in `stage_semantics.dart`, a poster, and an entry in `AvatarScene.drawn`.
- Three costumes are drawn: `batman`, `robocop`, `singularity`. Offer `AvatarCostume.drawn` only; `costume.onStage` turns any other into the pink hoodie. `CostumeLife` moves them and recolours the avatar for the Singularity. RoboCop and Batman hide the arm of the drawn salute: `wave` becomes a nod and a move of the costume. The voice filter follows the costume too ([voice](voice.md)).
- Not drawn yet: other clothes and tints, held props, the walk-off, weather, seasons, time of day.
- `parallax` stays at 0: the place must not follow the head.
- **Never stop painting the stage** (no early return at opacity 0, no singular transform). Rive advances only while painted, and a paused avatar never answers `gesture_done`.

## Basics

- `AvatarScene` lists the ten places: livingRoom, campfire, beach, deepSpace, cafe, mountainHut, forestCabin, trainCompartment, library, greenhouse.
- Legacy scene ids map as `library` → library and `forest` → forestCabin.
- Each place has a poster, `assets/rive/posters/<sceneId>.webp`.
- Rive types stay in `lib/features/avatar/presentation/` and `lib/core/design/rive/`. `test/architecture_test.dart` enforces it.
- The scene picker is the More menu's "Scenes" row (`ScenePickerSheet`). It sends the same `AvatarChangeRequested` as the `change_avatar` function.

## Home stage

Home is the Stage: `lib/features/home/presentation/widgets/stage/`, assembled by `widgets/home_content_stack.dart`.

- Top chips: History and the More menu.
- Live caption: `CaptionCubit` (talking barrel) shows the TTS sentence being played. `enabled` is persisted.
- Running-tool chip: `ChatState.activeTool`.
- `StatusGlow` and `StageComposer` (the orb is mic / send / stop).
- Keep the Rive scene and avatar layer free of `MediaQuery` and theme reads.

## Scene colours and theme

- The app theme is "Storybook night": ink `#16121D`, surface `#211B2B`, Fraunces for display, Manrope for body.
- `AppTheme.forScene(scene)` is cached per scene. `AppTheme.dark` is the living room. Both are built by `buildLookTheme(UiLooks.storybook, …)` in `lib/core/design/theme/app_theme.dart`.
- Look colours live only in `AppPalette`. `AppTokens` keeps only literal black/white shadow and highlight.
- `lib/app.dart` feeds `AvatarState.scene` into `MaterialApp.theme`, through a `BlocSelector` around the `MaterialApp` only, so the accent cross-fades (`AppMotion.slow`). Never rebuild the router or cubits on a scene change.
- `ScenePalette.fromAccent` is the single rule that derives `onAccent` and `glow`. Check colour pairs with `contrastRatio` (`lib/core/design/tokens/contrast.dart`).

| Scene | Accent |
| --- | --- |
| livingRoom | `#F4B860` |
| campfire | `#FF8552` |
| beach | `#FF9478` |
| deepSpace | `#B79CFF` |
| cafe | `#E8956B` |
| mountainHut | `#86D4C4` |
| forestCabin | `#A6CF6E` |
| trainCompartment | `#F59AB5` |
| library | `#E9CF6A` |

Role colours: error `#FF6B6B`, tertiary `#B79CFF`, success `#7BD88F`, warning `#F4B860`.

## Face and speech performance

Visemes and timing come from [voice.md](voice.md).

- `FacePerformer` (avatar domain, app-lifetime singleton) turns the director's emotion and the `SpeechTimeline` into one `FaceFrame` per frame: symmetric action units (AUs) plus per-side `left` / `right` `ActionUnitSides` offsets.
- Per frame, `RiveStageView` steps the performer, hands the frame to `HeadMotionSolver.followFace`, steps the solver, and gives the pose and the mouth to `StageLife`, which moves the head, the hair and the eyes.
- `lib/core/models/performance/mood_presets.dart` holds a mood's AUs; the drawn face of a mood is `MoodFace` (above).
- The performer also runs an idle life (`idle`), off in most tests.
- `TtsPlaybackService.interrupt()` (not `stop()`) marks a user interruption.
- A scene event in a reply (`[s:bigWave]`) plays if the place has it. If not, `AvatarCueService` holds it up to 10 s for the place the reply moves him to (`StagePlace`, told by `AvatarCubit`).
- Trace: `flutter test tool/face_speech_trace_test.dart` (arguments as env vars).
- To pose the face by hand, use the UI lab's `face` parameter ([below](#ui-lab-debug-builds)).

## Presence and idle

- The composer reports to `ComposerActivityService` (`lib/core/services/presence/`). `PerformanceDirector` turns that into intent fields: caret gaze, `lean`, backchannel `nodSerial`, `?` / `!` reactions.
- The director still tracks a held `prop` (the tablet during lookup tools, the newspaper for the news) and drops gestures while one is out. The stage draws none.
- `IdleLadder` has steps at 30 s, 2 min and 10 min. It freezes under battery saver (`PowerSaverSource`, `battery_plus`) or reduce motion.

## Personas

`BodyLanguageProfile.of(ChatPersona)` (`lib/core/models/performance/body_language.dart`; `normal` is the identity) reaches `AvatarCueService` through `AppLifecycleService.personaEvents` (the current chat's persona). It sets:

- the director: gesture rate, auto-gesture swaps, idle prop, glance period (applied at the next sentence);
- `FacePerformer`: posture (eased over 600 ms) and motion scale;
- the `IdleLadder` pace.

Trace: `flutter test tool/body_language_trace_test.dart`. A costume can also change the voice: see [voice.md](voice.md#costume-voice-effects).

## Captions

- The stage has a node on the mouth, `mouth_t`. `MouthAnchorReader` reads it after each advance into `MouthAnchorSource`. `StageFraming.artboardToStage` maps it through the avatar fit and `StageCameraView`.
- `StageCaptionBubble` sits beside the face or over the head, keeps clear from brows to chin, and follows at 8 Hz.
- It keeps its side and its line breaks for a whole sentence: it is laid out for the framing the camera glides to (`StageCameraView.arrival`), and a sentence that has no room at one end of the glide shows in the classic caption from its start.
- It hands over to the classic `StageCaption` for screen readers, text scale ≥ 1.5, no anchor, or no fit.
- Reduce motion places the bubble once per sentence.

## Camera

`CameraDirector` (avatar domain, rules only):

| Situation | Shot |
| --- | --- |
| reduce motion | medium, locked |
| scene event | wide |
| prop | `propInsert` (not fed: the Ghibli stage draws no prop) |
| speaking | medium; a sentence start (`CaptionEvent`) may reframe to `closeUp` or back, and adds a slow push-in |
| composing or thinking | medium |
| idle | wide |

- The camera never cuts (reduce motion's lock aside): the shots are framings of one drawing, 1.2 to 1.5x apart, and a cut between them reads as a jump. Every move is a `Glide` (minimum jerk) that leaves at the camera's current speed, so a command may interrupt a move at any time.
- A reply glides to medium. A later question, an emotion of 0.6 or more, or the fifth sentence on the same medium earns the close-up; the next plain sentence goes back. A framing holds at least 6 s (`minHold`); zoom and push-in together stay under 1.5x, where the drawings start to look soft.
- After a change here, run `./scripts/ftest.sh tool/camera_trace_test.dart`: it plays whole replies at 60 fps and prints the largest one-frame step (under 1 % today).
- Inputs come from `CameraFeed` (playback with a 1.5 s reply gap, intents, scene events) and from Home's stage widget (talking phase, reduce motion).
- `StageCamera` (no Rive types) frames the shot as one `ClipRect` + `Transform` over the stage only, never the chrome.
- `StageFraming` holds the shot rectangles and the pan clamp.
- The Rive view reads `StageRenderScale.of` into `RenderResolution.layout`: one texture size per shot, never per frame. It grows as a push-in starts and shrinks once a pull-back is over.

## World clock, weather and seasons

`WorldStateService` (`lib/core/services/world/`, app-lifetime lazy singleton) holds what the app knows of the world outside. **The stage draws none of it**: the weather of a place belongs to the place. Only the wind is used, by the wind bed ([voice.md](voice.md#ambient-beds)).

| Value | Source |
| --- | --- |
| `daylight` / `dusk` / `night` | `SunClock`, once a minute: sun times from the last own-location weather report, else a 45° N month table. Paused with the app. `pinClock` for the lab and the harness. |
| `rain`, `fog`, `wind` | the own-location weather report |
| `moonPhase`, `festive`, `spring`, `autumn` | `SkyCalendar` (swapped south of the equator once a report gave a latitude) |

- The weather tool changes the world only for own-location results (`onOwnLocationReport`), never for another city's lookup.
- `WorldWeatherSync` refreshes every 30 min only with an API key, an already granted location permission and battery saver off. It never asks for permission.

## Quality tiers

- `QualityTierService` gives the effective tier: min(benchmark, thermal cap, battery-saver cap, drift cap).
- The benchmark (bench version 2) waits for the stage's first scene, and for no cap and no forced tier.
- `ThermalSource` is the `yofardev/thermal` channel (Android `PowerManager`, Apple `ProcessInfo.thermalState`). Moderate → one tier down; severe or critical → low. Lifts after 120 s.
- `FrameDriftWatch` drops one tier for the session after three 10 s windows over budget × 1.25. Paused under a thermal cap, reset on a tier change.
- The drawing is the same on every tier. What changes:

| Tier | Frame budget (`QualityTier.frameBudgetMs`) | Mouth anchor read | Camera push-in |
| --- | --- | --- | --- |
| ultra | 8.3 ms | every frame | yes |
| high | 11.1 ms | every 2nd frame | yes |
| low | 16.7 ms | once per sentence, so the bubble is placed once | no |

Frame-cost tools: [rive-pipeline.md](rive-pipeline.md#performance).

## Accessibility

- `StageSemantics` exposes one node (scene + phase), with a custom action per thing that can be touched. The Rive view is excluded from semantics.
- `ReduceMotionSource` (`lib/core/services/motion/`) is followed live.
- `GlassPanel` is opaque under high contrast.
- Haptics go only through `FoleyService` (`test/haptics_path_test.dart`).

## UI lab (debug builds)

`/ui-lab` (Settings → "UI lab") previews scenes, Home layouts and composer states. It keeps its avatar across scene layers with a `GlobalKey`.

VM service extensions:

| Extension | Purpose |
| --- | --- |
| `ext.yofardev.uiLab.open` | open the lab (registered in `app_router.dart`) |
| `ext.yofardev.uiLab.configure` | set parameters, as JSON strings |
| `ext.yofardev.uiLab.state` | read the current configuration |

`configure` parameters:

- `scene`, `layout`, `composer`, `tab`, `panelCollapsed`
- `accentHueOverride`, `glassAlphaScale`, `radiusScaleOverride`
- `face`: JSON with every AU 0..1, side offsets −1..1, `lipTuck` / `tongueUp` / `breath`, `roll`, `blink` (only what the stage draws shows)
- `shot` (`wide|medium|closeUp|propInsert`, cuts the lab's stage camera)
- `tier` (`low|high|ultra|auto`, `QualityTierService.forceTier`)
- `rain`, `fog`, `moonPhase`, `festive`, `spring`, `autumn`, `wind`, `date`, `parallax`, `prop`, `topTint`, `hatTint`: accepted, but the stage draws none of them

macOS stops rendering covered Flutter windows: keep the window unoccluded when capturing.
