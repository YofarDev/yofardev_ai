# The avatar and the stage at runtime

How the app drives the Rive avatar and scenes. Names shared with the `.riv` files are defined in [rive/CONTRACT.md](../rive/CONTRACT.md) (the "contract vN" notes below point to its entries). The Dart mirror is `lib/features/avatar/presentation/rive/avatar_rive_contract.dart`. How the files are built: [rive-pipeline.md](rive-pipeline.md).

## Contents

[The Ghibli stage](#the-ghibli-stage-contract-v27) ·
[Basics](#basics) ·
[Home stage](#home-stage) ·
[Scene colours and theme](#scene-colours-and-theme) ·
[Face and speech](#face-and-speech-performance) ·
[Light](#light-rig) ·
[Presence and props](#presence-idle-and-props) ·
[Gestures and hands](#gestures-and-hands) ·
[Wardrobe and personas](#wardrobe-tints-and-personas) ·
[Captions](#captions) ·
[Camera](#camera) ·
[Journeys](#journeys-and-thresholds) ·
[Avatar passage](#avatar-passage) ·
[NPCs](#npcs) ·
[Drags](#scene-drags) ·
[World](#world-clock-weather-seasons-and-sky) ·
[Quality tiers](#quality-tiers) ·
[Accessibility](#accessibility) ·
[UI lab](#ui-lab-debug-builds)

## The Ghibli stage (contract v27)

**What Home and the lab show since December 2026.** The rest of this page describes the older vector stage where it talks about `avatar.riv`, `scenes/*.riv`, the wardrobe, the camera's parallax, journeys, thresholds, NPCs, drags and weather: that code is still in the repository, but nothing on Home uses it.

- One file, `assets/rive/stage.riv`, holds the place **and** the avatar (832 x 1248, `Fit.cover`). Sources and build: [rive/ghibli/README.md](../rive/ghibli/README.md). Reasons and light values: [the design](superpowers/specs/2026-12-24-ghibli-stage-design.md).
- The file has no logic. `StageLife` (`avatar/domain/services/stage_life/`, pure Dart) computes every number of a frame; `RiveStageView` writes them, maps touches and reports the mouth.
- All ten places are drawn. `greenhouse` exists only on this stage (no old `.riv`, `isDiorama` is false). Offer `AvatarScene.drawn` only; `scene.onStage` turns any other stored scene into the campfire.
- Rooftop and workshop were removed: `sceneFromStoredBackground` opens a chat stored there in the living room or on the beach. Read a stored scene through it (`StoredSceneConverter` in models), never `byName`.
- The small living details (birds, drops, dust, breathing leaves…) are loops inside the file (`rive/ghibli/modules/88_details.py`), the one exception to "no logic": `StageLife` only writes `vivant`, 0 under reduced motion. `CostumeLife` times the glints: `lunettes_reflet` on the glasses, `tenue_reflet` on RoboCop's chest and Batman's emblem. Every animal, object and drop among them is a painted drawing played picture by picture (`details_prep.py`, `dessins.py`), never a shape written in code.
- A change of place is a cross-fade in the file. DI passes `thresholdJourneys: false` to `AvatarCubit`; the hold ends at `onSceneShown`.
- Inline directions in a reply's `message` fire at the start of each spoken sentence, or as the sentence arrives in text mode. For example, `[scene:library] Come in. [s:lightning][mood:surprised] Did you see that? [costume:singularity] Listen to my voice. [costume:none][scene:campfire] Back home.` Use one place, costume and mood per sentence. The last of each wins. Gestures still use `[g:wave]`.
- Playback saves only the changes it reaches, in the chat that asked for them. Inline directions override the matching top-level JSON fields, and stored messages omit the tags. A costume named in the text gives its voice to the sentences that follow, before it shows. The default prompts invite improvised tours for “Show me what you can do”.
- Gestures: `wave` is drawn; `nod`, `headshake`, `think`, `laugh` are head moves. Any other ends at once, and all of them answer `gesture_done`.
- When nobody speaks to it, the avatar has the campfire's idle life everywhere except in the places listed in `placeLooks` (`stage_life/place_looks.dart`), today the library (shelves, clock, lamp, user) and the living room (cat, moth at the lamp, window, user, or lost in thought): few, long looks, no yawn, pout or raised brows, a sigh every three to six minutes. There the stage also ignores the idle ladder's glances (`HeadTarget.idle`); tools, typing, speech and touches still lead the head.
- In the library the avatar reacts to the storm (`stage_life/storm_reaction.dart`). `LibraryLife` announces each flash (`StageLifeEvent.lightning`) with the wait to its thunder (`thunderWait`): the avatar looks up, braces just before the clap, shuts its eyes at it, looks at the user and breathes out. Strikes close together get a glance, then a blink; a clap less than a second after the flash always gets everything. A finger, a touch, speech or a held head comes first, a mood keeps its mouth and brows, and reduced motion has no flash, so no reaction.
- In the living room, after about a minute and then every two to four, the avatar blinks slowly at the cat (`stage_life/cat_greeting.dart`). `catWatched` on the frame keeps the cat awake to see it; three times out of four it answers (`catAnswers`: eyes shut, an ear twitches). Speech, a finger, a held head or a mood comes first. A reaction holds the face through a `FacePose`.
- The idle ladder's tablet (after 2 and 10 minutes of silence) is not drawn: DI passes `idleProps: false` to `PerformanceDirector`, so neither the head nor the camera goes to it and the idle life goes on.
- Moods: `MoodFace` (`stage_life/mood_life.dart`) is the table, one face per `AvatarMood`: brows and their tilt, eyelids, eyes, head, corners of the mouth, silent mouth. `MoodLife` eases from one to the next. In speech the mouth's shape, the head and the eyes belong to the speech; corners, brows and eyelids stay the mood's. A finger leads the head and the eyes. No yawn, pout or raised brows over a mood. The AU presets below no longer draw anything here: only `FacePerformer.browBeat` is added to the brows.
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

## Basics

- The character is `assets/rive/avatar.riv`. The nine old scenes are `assets/rive/scenes/<sceneId>.riv`: livingRoom, campfire, beach, deepSpace, cafe, mountainHut, forestCabin, trainCompartment, library. All are bundled.
- Legacy scene ids map as `library` → library and `forest` → forestCabin.
- Each scene has a poster, `assets/rive/posters/<sceneId>.webp`.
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

Contract v6. Visemes and timing come from [voice.md](voice.md).

- `FacePerformer` (avatar domain, app-lifetime singleton) turns the director's emotion and the `SpeechTimeline` into one `FaceFrame` per frame: symmetric action units (AUs) plus per-side `left` / `right` `ActionUnitSides` offsets, written as the 14 `au…L` / `au…R` contract numbers.
- Per frame, `RiveAvatarView` steps the performer, hands the frame to `HeadMotionSolver.followFace`, steps the solver, then writes the face through `AvatarFaceWriter`. The head's nods and roll drive the hair follow-through (`hairLag*`). `gazeLock` and `saccadeSerial` steer the eyes.
- Moods are AU presets (`lib/core/models/performance/mood_presets.dart`). The `mood` enum only drives accents: blush, sweat, anger mark.
- The performer also runs an idle life (`idle`), off in most tests.
- `TtsPlaybackService.interrupt()` (not `stop()`) marks a user interruption.
- A scene event in a reply (`[s:bigWave]`) plays if the place has it. If not, `AvatarCueService` holds it up to 10 s for the place the reply moves him to (`StagePlace`, told by `AvatarCubit`).
- In the Rive file: the blink is a lid sweep on lid bones (`BlinkDrive`), the jaw drops the chin through the 3/4 outline bones, and the arms are a bone chain with skinned sleeves and an IK constraint (`rive/tools/arm_rig.py`; gestures key `HandTarget*`).
- Evidence: `tool/face_speech_trace_test.dart` (run with `flutter test`, arguments as env vars) and `uv run rive/tools/review_face.py`. History gates accept at most 1/255 renderer noise; clamp gates are exact.
- To pose the face by hand, use the UI lab's `face` parameter ([below](#ui-lab-debug-builds)).

## Light rig

Contract v7.

- One light rig per scene lives in `rive/tools/art_bible.py` (`SCENES`). `SceneLights.of(scene)` (`lib/core/design/tokens/scene_lights.dart`, colours in `AppPalette`) mirrors it; a Python test keeps the two equal. The values are also exported as `SceneVM` defaults, which `check_contract.py` compares.
- `AvatarLightWriter` writes the `light*` numbers and colours to the avatar once per scene change.
- Firelight flicker loops inside the files (`lightFlicker` blend), never from Dart.
- The UI reads the static rig through `context.tokens.scene.glassTint` / `captionInk`.
- With a world clock, the avatar's rig leans 35 % toward day light (`SceneLights.at`).

## Presence, idle and props

- The composer reports to `ComposerActivityService` (`lib/core/services/presence/`). `PerformanceDirector` turns that into intent fields: caret gaze, `lean`, backchannel `nodSerial`, `?` / `!` reactions.
- The director owns the `prop`:

| Prop | When |
| --- | --- |
| `AvatarProp.tablet` | lookup tools, and idle stages ≥ 2 (`idleProps`, off in the app) |
| newspaper | `getMostPopularNewsOfTheDay` |

- Gestures are dropped while a prop is out. Props share one put-away (~420 ms) and the director holds gestures until it ends.
- `IdleLadder` has steps at 30 s, 2 min and 10 min. It freezes under battery saver (`PowerSaverSource`, `battery_plus`) or reduce motion.
- Parallax: `ParallaxSource` (`lib/core/services/motion/`; accelerometer through `sensors_plus` on phones, pointer elsewhere) feeds `parallaxX` / `parallaxY` to every scene. The tilt sign follows a window: right edge down moves the near planes right.

## Gestures and hands

Contract v11.

- Hand poses are articulation, not geometry. Every hand copy's `rest` group has five digit pivots that copy their side's driver (`rive/tools/hand_rig.py`, `HAND_POSE_DRIVERS`). A `HandRest` layer keys the drivers at identity; a gesture keys only the digits that move. The `back` pose is minted and dropped (it equals `rest`).
- `thumbsUp`; `count` (played automatically on list sentences); `grab` (contact at frame 23, about 380 ms, at the hook point (628, 560)).
- `gestureId` `signature` plays the worn costume's move (transitions check both `gestureId` and costume). `AvatarCubit` requests it once after a walk-off puts a new costume on. It is not an LLM cue.
- The jacket (`rive/tools/jacket_art.py`) is drawn by both `avatar.riv` (`AvatarVM.jacket`, held by the fist on the viewer's right) and `journey.riv` (`JourneyVM.jacket`, on the threshold's hook: the book's ribbon). Book journeys add the `grab` and `hang` beats, and `AvatarCubit` flips both values in one state at the contact.

## Wardrobe, tints and personas

Contract v13.

- Colour variants: `topTint` / `hatTint` recolour listed garment shapes only (never ink, prints, skin or costumes). In Dart: `AvatarTint` and `WardrobeTints` (`lib/core/design/tokens/`, the palette of record). They are stored under the map keys `topTint` / `hatTint` (missing = none) and written transparent under a costume (`AvatarTintWriter`).
- In December (festive window), a chat in the default outfit is *shown* in `santaHat` and `christmasSweater` (`shownWardrobe` in `seasonal_wardrobe.dart`). It is never saved.
- The architecture test bans the substring `Outfit` under `lib/`.
- Personas: `BodyLanguageProfile.of(ChatPersona)` (`lib/core/models/performance/body_language.dart`; `normal` is the identity) reaches `AvatarCueService` through `AppLifecycleService.personaEvents` (the current chat's persona). It sets:
  - the director: gesture rate, auto-gesture swaps, idle prop, glance period (applied at the next sentence);
  - `FacePerformer`: posture (eased over 600 ms) and motion scale;
  - the `IdleLadder` pace.
- Trace: `flutter test tool/body_language_trace_test.dart`.
- Costumes can also change the voice: see [voice.md](voice.md#costume-voice-effects).

## Captions

- The avatar file has a `MouthAnchor` node on the upper-lip bone. `MouthAnchorReader` reads it after each advance into `MouthAnchorSource`. `StageFraming.artboardToStage` maps it through the avatar fit and `StageCameraView`.
- `StageCaptionBubble` sits beside the face or over the head, keeps clear from brows to chin, and follows at 8 Hz.
- It keeps its side and its line breaks for a whole sentence: it is laid out for the framing the camera glides to (`StageCameraView.arrival`), and a sentence that has no room at one end of the glide shows in the classic caption from its start.
- It hands over to the classic `StageCaption` for screen readers, text scale ≥ 1.5, journeys, prop inserts, no anchor, or no fit.
- Reduce motion places the bubble once per sentence.

## Camera

Contract v10.

`CameraDirector` (avatar domain, rules only):

| Situation | Shot |
| --- | --- |
| reduce motion | medium, locked |
| journey or scene event | wide |
| prop | `propInsert` (not fed: the Ghibli stage draws no prop) |
| speaking | medium; a sentence start (`CaptionEvent`) may reframe to `closeUp` or back, and adds a slow push-in |
| composing or thinking | medium |
| idle | wide |

- The camera never cuts (reduce motion's lock aside): the shots are framings of one drawing, 1.2 to 1.5x apart, and a cut between them reads as a jump. Every move is a `Glide` (minimum jerk) that leaves at the camera's current speed, so a command may interrupt a move at any time.
- A reply glides to medium. A later question, an emotion of 0.6 or more, or the fifth sentence on the same medium earns the close-up; the next plain sentence goes back. A framing holds at least 6 s (`minHold`); zoom and push-in together stay under 1.5x, where the drawings start to look soft.
- After a change here, run `./scripts/ftest.sh tool/camera_trace_test.dart`: it plays whole replies at 60 fps and prints the largest one-frame step (under 1 % today).
- Inputs come from `CameraFeed` (playback with a 1.5 s reply gap, intents, scene events) and from Home's stage widget (talking phase, reduce motion, journey).
- `StageCamera` (no Rive types) frames the shot as one `ClipRect` + `Transform` over the composited stage only: scene, avatar, journey, front. Never the chrome.
- `StageFraming` holds the shot rectangles in the bust-framed `Avatar` artboard and the pan clamp.
- The Rive views read `StageRenderScale.of` into `RenderResolution.layout`: one texture size per shot, never per frame. It grows as a push-in starts and shrinks once a pull-back is over.

## Journeys and thresholds

A background change (`leaveAndComeBack` with a background) is a journey run by `AvatarCubit`.

- Phases (`JourneyPhase`): pull back, open, exit, close, cut, arriveOpen, enter, arriveClose, vanish. Timings are in `JourneyTiming`.
- `JourneyPlanner` picks the threshold family for each of the 90 ordered scene pairs:

| Pair | Family | Count |
| --- | --- | --- |
| to deepSpace | rocket | 9 |
| from deepSpace | portal | 9 |
| among campfire, beach, forestCabin | path | 6 |
| every other pair | pop-up book (`JourneyFamily.book`) | 66 |

- `JourneyLayer` is the scene view's `middle`. It draws the lazy `assets/rive/journeys/journey.riv` from `JourneyChoreography`. The threshold sits at artboard x 640.
- `RiveSceneView` decodes `AvatarState.preloadScene` during the walk-off and calls `onSceneShown` once the new file is drawn. The cut waits for it, at most 3 s.
- `vignetteKey` / `vignetteAmbient` are written for every family, with the light of the scene that is not on screen. They light the book's card, the portal core, the path's far end and the rocket's porthole. The book's own rim keeps `lightKey` / `lightAmbient`.
- Reduced motion replaces a journey with a 200 ms dip-cut (`JourneyState.reduced`).

### The book (contract v15)

- `journey.riv` has `book`, `unfold` (the riffle and the pop-up vignette; other thresholds ignore it) and one `dest<Scene>` per scene. Exactly one is nonzero: the vignette and the cover's foil medallion show that scene (the destination on the exit side, the origin from the cut on).
- Staging is app-side in `JourneyChoreography`; `JourneyTiming` holds the windows:
  - open: a slow barely-open crack → the cover swings around the spine (edge-on glint, lands at 1010 ms) → riffle (from 850 ms, overlapping the swing) → panels and hero card stand up (fully landed at `unfold` 0.89, so the grab and exit rows that snap `unfold` to 1 change nothing);
  - close: a 200 ms fold flutter → the cover falls with a rebound;
  - arrival: the swing runs from the hold to 450 ms, without the crack.
- Foley follows the book through `AvatarCubit`'s optional `FoleyService`: paper 850 ms into open, click 580 ms into close, paper 470 ms into arriveOpen. Reduced journeys stay quiet.
- The jacket hangs on the ribbon, at the hook point (628, 560).

### Portal, path, rocket (contract v16)

- The portal tears open (`portal` bump), its vortex irises with `open`, and its comets are `TrimPath` offsets on the loop.
- The path is a scalloped thicket with a lantern and a lit tunnel.
- The rocket is staged app-side. It lands with `lift` in the open beat before boarding (hatch from 750 ms). It lifts off with `_LiftOffCurve` (`JourneyTiming.liftOff` 1000 ms; the first `ignition` 350 ms crawl through the file's 0–0.02 rumble and smoke band). It takes off empty in `vanish` (`JourneyTiming.vanishOf`).

## Avatar passage

Contract v17. The avatar goes *into* the threshold.

- `JourneyLayer` draws the path, portal and rocket **under** the avatar. The book is drawn over it only mid-passage, while the avatar folds into its gutter (`JourneyLayer.thresholdOverAvatar`); otherwise under, so the standing avatar's phase bubble overlays the open book.
- It paints the avatar through `AvatarPassageBox` (clip, transform, opacity, colour filter; layers only while they act).
- The passage is pure Dart: `JourneyPassage.of(family, u, x)`. `u` runs on the beat's clock (`exitWindow` / `enterWindow`, about 1 s of the 1.6 s walk). `x` comes from `PresenceWalk`, a mirror of `gen_avatar.walk_tracks`.

| Family | Effect |
| --- | --- |
| portal | pull, anticlockwise spin, glow in the far scene's key |
| path | recedes, becomes a silhouette |
| rocket | shrinks, hops onto the hatch sill, clipped to the opening |
| book | folds |

- Its points mirror `gen_journeys.py` (`test_journeys.py::test_the_passage_mirrors_the_journey_geometry`).
- **Never stop painting the avatar** (no early return at opacity 0, no singular transform). The Rive avatar advances only while painted, and a paused avatar never sends `presence_done`.

## NPCs

- Each scene has one NPC (`SceneVM.npc` / `npcX` / `npcLook`), run by `NpcDirector` (avatar domain, pure behaviour trees) through `NpcFeed` and `SceneNpcWriter`. The low tier holds `rest`.
- Examples: cat, owl, crab, alien, squirrel (forestCabin), ladybug (trainCompartment), mouse (library). The shared generator is `rive/tools/scene_npc.py`.
- The beach gulls are a second NPC slot (`npc2*`, `GullFlock`).

## Scene drags

Contract v12. Drags are Flutter gestures, not Rive listeners.

`SceneDragSurface` (a handle recognizer on the scene layer, accepts at 3 px) → `PropDragController` (`Fit.cover` and plane parallax → artboard pixels, tap-after-drag filter, ends on a scene swap) → `PropDragPhysics` (pure) → `SceneDragWriter`.

- Kinds: pull, poke (absolute; tip box from `gen_scenes.POKE_TIP` / `POKE_RANGE`), trail, spin, aim. Examples: forestCabin `pinwheel` (spin), trainCompartment `chain` (pull → `whistle`), library `ladder` (aim).
- `SceneDrags` (domain) mirrors the drag table in the contract; a test parses CONTRACT.md.
- Haptics and the `bell` foley go through `FoleyService.haptic`, behind the sound-effects setting. An impact passes the 60 ms gate after a selection click.
- The avatar's `RiveWidget` hit-tests `transparent` inside `AvatarZoneHitGate`: the avatar claims a pointer only on `HitHead` / `HitBody`, and the scene behind gets the rest.

## World clock, weather, seasons and sky

`WorldStateService` (`lib/core/services/world/`, app-lifetime lazy singleton) holds the world. Writers push it into `SceneVM` (`SceneVM.rain`, `SceneVM.fog`, `SceneVM.night`, `SceneVM.moonPhase`, …).

| Value | Source | Notes |
| --- | --- | --- |
| `daylight` / `dusk` | `SunClock`, once a minute | Sun times from the last own-location weather report, else a 45° N month table. Paused with the app. `pinClock` for the lab and the harness. Sky-plane veils in livingRoom, campfire, beach. |
| `night` | (1 − daylight) × (1 − dusk) | 0 without a world clock. Only the beach binds it. |
| `rain` (0–1) | weather tool, `WorldWeatherSync`, `setRain` | Written by `SceneRainWriter` on every scene load and change. campfire (streaks, wet ground and tent, steam off the logs, damped flare), beach and the living-room window bind it; deepSpace ignores it. |
| `fog` | own-location report (`WeatherReport.fogIntensity`) | |
| `wind` | `WeatherReport.windIntensity` (`wind.speed` / 12) | Drives the wind bed ([voice.md](voice.md#ambient-beds)). |
| `moonPhase` | `SkyCalendar` (mean synodic month) | `1 − p` south of the equator once an own-location report gave a latitude. `SceneVM.moonPhase` −1 = the default drawn moon. Written by `SceneSkyWriter`. |
| `festive` | `SkyCalendar`, 1 Dec – 6 Jan | |
| `spring` / `autumn` | `SkyCalendar.season` (meteorological, 7-day ramps, swapped in the south) | Written by `SceneSeasonWriter`. forestCabin, campfire, livingRoom, trainCompartment bind them. |

Weather rules:

- The weather tool changes the world only for own-location results (`onOwnLocationReport`). Any city's lookup reaches the tablet card (`TabletWeatherSource` → `tabletWeather` / `tabletTemp`), never the world.
- `WorldWeatherSync` refreshes every 30 min only with an API key, an already granted location permission and battery saver off. It never asks for permission.

Weather in front (contract v9): a scene file may carry a second artboard, `SceneFront` (near rain sheet, splashes, `lightFog` rain mist, all at opacity `rain`; for example campfire, beach, forestCabin). `RiveSceneView` takes the avatar as `middle` and draws `SceneFront` above it, under `IgnorePointer`, only while rain > 0. It is created from the already loaded file; `SceneFrontFollower` holds the Rive-free logic. The low tier has no `SceneFront`.

## Quality tiers

Contract v14.

- `QualityTierService` gives the effective tier: min(benchmark, thermal cap, battery-saver cap, drift cap).
- The benchmark (bench version 2) waits for the stage's first scene, and for no cap and no forced tier.
- `ThermalSource` is the `yofardev/thermal` channel (Android `PowerManager`, Apple `ProcessInfo.thermalState`). Moderate → one tier down; severe or critical → low. Lifts after 120 s.
- `FrameDriftWatch` drops one tier for the session after three 10 s windows over budget × 1.25. Paused under a thermal cap, reset on a tier change.
- `SceneVM.tier` (default ultra) is written by `SceneTierWriter`.

| Tier | Frame budget (`QualityTier.frameBudgetMs`) | Scene art | Mouth anchor read |
| --- | --- | --- | --- |
| ultra | 8.3 ms | everything | every frame |
| high | 11.1 ms | dense effects halved | every 2nd frame |
| low | 16.7 ms | also no ambient loops, fog veils reduced to one fill | once per sentence |

Low also has: no `SceneFront`, no parallax, no camera creep, transparent tints, the bubble placed once per sentence, NPCs at rest. Bench and frame-cost tools: [rive-pipeline.md](rive-pipeline.md#performance).

## Accessibility

- `StageSemantics` exposes one node (scene + phase), with a custom action per prop and drag handle (`tapProp` / `PropDragController.performAccessibilityAction`). The Rive layers are excluded from semantics.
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
- `face`: JSON with every AU 0..1, side offsets −1..1, `lipTuck` / `tongueUp` / `breath`, `roll`, `blink`
- `parallax`, `prop`, `topTint`, `hatTint`
- `rain` (0..1, goes to `WorldStateService.setRain`)
- `shot` (`wide|medium|closeUp|propInsert`, cuts the lab's stage camera)
- `tier` (`low|high|ultra|auto`, `QualityTierService.forceTier`)
- `spring`, `autumn` (0..1, null = the calendar)
- `wind` (0..1, null = unknown)

macOS stops rendering covered Flutter windows: keep the window unoccluded when capturing.
