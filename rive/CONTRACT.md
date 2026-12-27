# Rive contract

**The single source of truth for every name the app and the `.riv` files share.**

- `stage.riv` is built from `rive/ghibli/`. Its Dart mirror is
  `lib/features/avatar/presentation/rive/ghibli_stage_contract.dart`.
- `ui_kit.riv` is built from `rive/tools/gen_ui_kit.py`. Its Dart mirror is
  `lib/core/design/rive/ui_kit_contract.dart`.
- To change a name, edit this file first, then the file's source and its Dart mirror, and add a
  line to `rive/CHANGELOG.md`.

Names are case-sensitive and must match exactly, both in the files and in Dart. The "vN" notes
follow the versions of this contract; what v1 to v17 described (a vector avatar, one file per
scene, the journeys between them) was removed in December 2026 and is in the Git history.

## `assets/rive/stage.riv` (v18, living room v19, train v20, costumes v21, later places v22, two places removed v23, small details v24, the hut's hearth v25, mood faces v26, the spaceship's sky v27)

The stage on the home screen: one artboard `Main` (832 x 1248, `Fit.cover`), state
machine `Main`, view model `Ghibli`, with the place **and** the avatar. Every property, its
range and who writes it: `docs/superpowers/specs/2026-12-24-ghibli-stage-design.md`.

- Embedded images (webp) are allowed in this file, and only in this one.
- Since v22 the file only names the pictures of its newer places (a referenced image
  asset, `<StagePlace>-<name>`): they are bundled as
  `assets/rive/stage/<StagePlace>-<name>.webp`, and the app loads them when the place is
  wanted and frees them when it has left the screen. `build.sh` writes that folder.
- Places: campfire, hut, since v19 the living room (`bgSalon`,
  `lumiereGauche`, `salon*`) and since v20 the train compartment (`bgTrain`,
  `train*`). At their defaults these leave the other places as in v18.
- Six places since v22, each over all the others at its opacity number: the library
  (`bgBiblio`, `biblio*`, `eclair`, `foudre`, `foudreVue`), the café (`bgCafe`, `cafe*`),
  the beach (`bgPlage`, `plage*`), the forest cabin (`bgForet`, `foret*`), the spaceship
  (`bgVaisseau`, `vaisseau*`) and the greenhouse (`bgSerre`, `serre*`). `pluieA` and `pluieB` are the rain of the three rainy
  ones. The `bg*` numbers are 0 by default, which leaves the file as in v21.
- v23 removes the rooftop (`bgToits`) and the seaplane workshop
  (`bgAtelier`, `atelier*`). A chat stored in one of them opens in the living room, or on
  the beach.
- The train's landscape does not move by itself: the app writes one phase (0 to 1, it
  wraps) per depth. `trainRideau` picks one of five drawings of the curtains, it is
  never between two.
- Costumes since v21: Batman, RoboCop and the Singularity, worn over the same head
  (`tenue_*`). `tenue_corps` picks the body (0 the hoodie, 1 Batman, 2 RoboCop), never
  between two; what is not worn is not computed. The salute exists only with the hoodie
  (and the Singularity, which is the hoodie's outline). At their defaults the file looks
  as in v20.
- v24 adds the small details that make each place and costume live (birds, drops, dust,
  a shooting star, leaves that breathe…). The file plays them by itself, in loops of 12
  to 48 s that run only while their place shows and `vivant` is above 0 (1 by default;
  the app writes 0 under reduced motion, which leaves the places as in v23).
  `lunettes_reflet` (-1..1, -1 off, the default) slides a glint across the glasses, and
  `tenue_reflet` also crosses Batman's emblem.
- v25 gives the hut a life of its own (`HutLife`): a flame drawn picture by picture
  (`foyer_image`, 0 to 71, with `foyer_s` its height and `foyer_p` its lean in radians),
  how bright the hearth is (`foyer_feu`), a kettle (`foyer_bouilloire`, radians,
  `foyer_vapeur`), a gust of snow (`foyer_rafale`, `foyer_voile`), the lantern
  (`foyer_lanterne`) and twelve sparks (`foyer_e0..11x`, `y`, `o`). Nothing loops by itself
  in the hearth any more. `vapeurImage` (0 to 23) picks the drawing of the steam, for the
  kettle and for the café's cup and machine. `cadre` now slides the hut too.
- v26 gives moods their own face: `bendL`, `bendR` (-1..1, 0 by default, 1 up) bend each
  corner of the mouth (left and right of the screen) over any `viseme`; `browTilt` (-1..1,
  0 by default) turns the brows, 1 lifts their inner ends (worry), -1 drops them (anger).
  The eyes go further: `gazeX` moves the pupils by 34 px and `gazeY` by 26 (24 and 16
  before), so the app writes its idle and speaking looks 24/34 and 16/26 smaller.
- v27 gives the spaceship a sky (`ShipLife`). The sun: `vaisseauSoleil` (0..1, how bright the day is), `vaisseauSoleilX` (0..1
  along the horizon), `vaisseauSoleilY` (0 behind the planet, 1 above it), `vaisseauEclat`
  (0..1 between two drawings of its glare). The rush: `vaisseauBond` (0..1) and
  `vaisseauTraits` (phase of the streaks). Drawings picked one at a time:
  `vaisseauMeteoreImage` (0 to 19) and `vaisseauJet` (0 to 7, the shuttle's flame).
  `vaisseauMeteoreX` (px) shifts a meteor, `vaisseauNavetteY` (0..1) is how high the
  shuttle has climbed. `vaisseauMeteoreT` is gone. All are 0 by default. The aurora is a
  32 s loop of the file, off when `vivant` is 0.
- Budget: at or under 5 MB (the campfire's flame alone is 126 drawings, 1 MB; the hut's
  72 drawings, half of one), and 1.3 MB for
  `assets/rive/stage/`.
- The mouth is the node `mouth_t`.
- Generated by `rive/ghibli/build.sh` (myotion), never edited by hand.

## Budgets (anti-jank)

- `stage.riv`: see its section above.
- Keep blur, feather and mesh deformation to a minimum.
- `ui_kit.riv` must stay at or under 150 KB. At most one UI-kit artboard animates continuously
  on screen at once (the orb or the glow), and none animates while `reduceMotion` is true.

## `assets/rive/ui/ui_kit.riv`

The v4 UI kit (design: `docs/superpowers/specs/2026-10-26-v4-ui-redesign-plan.md` §5). One file,
several artboards. The app loads it lazily, once, and creates one controller per widget.

- Every artboard has a state machine named `Main` and its own view model named `<Artboard>VM`
  (for example `ComposerOrbVM`). The app binds each artboard to its own view-model instance.
- **No Rive events and no Rive listeners.** The app owns taps and the 48 dp hit areas (the
  Flutter runtime does not apply listener → view-model trigger writes).
- Colors are view-model `color` properties: the app writes the current scene's theme colors, so
  nothing in the file hard-codes the accent. The file's default values use Storybook night
  (accent `F4B860`, ink `16121D`, paper `F3EBDD`).
- `reduceMotion` = true stops every ambient loop (pulse, breathing, orbiting). State changes still
  animate, in 120 ms or less.

| Artboard | Size | Property | Type | Values / range |
|---|---|---|---|---|
| `ComposerOrb` | 96×96 | `state` | enum | idle, typing, listening, thinking, speaking, error |
| `ComposerOrb` | 96×96 | `level` | number | 0–1, microphone input level (used while listening) |
| `ComposerOrb` | 96×96 | `accent` | color | disc fill |
| `ComposerOrb` | 96×96 | `onAccent` | color | glyph |
| `ComposerOrb` | 96×96 | `reduceMotion` | boolean | |
| `StatusGlow` | 480×200 | `phase` | enum | idle, waiting, generating, speaking, error |
| `StatusGlow` | 480×200 | `accent` | color | glow tint |
| `StatusGlow` | 480×200 | `reduceMotion` | boolean | |
| `ToolIcon` | 48×48 | `kind` | enum | search, weather, news, memory, generic |
| `ToolIcon` | 48×48 | `running` | boolean | animates while true |
| `ToolIcon` | 48×48 | `tint` | color | glyph |
| `Toggle` | 104×64 | `value` | boolean | the knob slides when it changes |
| `Toggle` | 104×64 | `accent` | color | track when on |
| `Toggle` | 104×64 | `track` | color | track when off |
| `Toggle` | 104×64 | `knob` | color | knob |
| `Mark` | 256×256 | `play` | trigger | plays the logo sting once |
| `Mark` | 256×256 | `accent` | color | sting accent |

**ComposerOrb states:**
- idle: a mic glyph on the accent disc.
- typing: the mic morphs into a send arrow.
- listening: the disc becomes a ring that pulses with `level`.
- thinking: slow breathing with three orbiting dots (matches the avatar's `phase=generating`).
- speaking: a stop square.
- error: one horizontal shake (400 ms or less), then it holds still.

**StatusGlow phases** (a soft horizontal glow behind the composer):
- idle: faint and still.
- waiting: a gentle drift.
- generating: slow breathing.
- speaking: a brighter shimmer.
- error: one dim pulse.

**Scene posters:** `assets/rive/posters/<sceneId>.webp`, one per drawn place
(`AvatarScene.drawn`), 540×960, at most 40 KB each. Rendered from the rest pose of the drawn
stage (`stage.riv`), with no avatar. Used by
the Stage's scene picker (v12).
