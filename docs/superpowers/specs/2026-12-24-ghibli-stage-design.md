# The Ghibli stage: design

Decision of 2026-12-24: the avatar and the scenes are redone in a retro Ghibli
style, 2D, drawn as images and animated in one Rive file. This document says how
the new stage replaces the old one in the app.

## What is on screen

`assets/rive/stage.riv` (3.7 MB, generator in `rive/ghibli/`, `./build.sh`) holds
**one artboard, 832 x 1248, with the place and the avatar together**, drawn with
`Fit.cover`. It has no logic of its own: Dart writes every number, every frame.

| Place | `AvatarScene` | What lives |
| --- | --- | --- |
| Campfire | `campfire` | clouds, leaves, fire, owl; the fire and the owl can be touched |
| Hut | `mountainHut` | the avatar |
| Living room, at night | `livingRoom` | the lamp, the cat, clouds, plants, the windows of the city; the lamp and the cat can be touched |
| Train | `trainCompartment` | the landscape, the curtains, a tunnel now and then; the curtains can be touched |
| Library, stormy night | `library` | rain, clouds, lightning that lights the room, a clock at the real time and its pendulum; touch the lamp, the clock (it chimes), the window (a flash, then the thunder) |
| Café, rainy evening | `cafe` | rain, people in the street, steam, a cat asleep; the window fogs up and a finger wipes it; touch the machine for an espresso |
| Beach | `beach` | clouds, waves that wet the sand, birds far away, a gull; touch the gull (it flies off and comes back) or the sea |
| Forest cabin | `forestCabin` | wind in the branches, rays of sun, falling leaves, birds, a squirrel; touch the squirrel (it runs away) or the branch (leaves fall) |
| Spaceship | `deepSpace` | a planet and its clouds under the Milky Way, an aurora, meteors, a shuttle, a radio, a fern; now and then the sun rises over the horizon and lights the cabin and the avatar; touch the lamp on its chain (day or night in the cabin), the horizon (the sun rises) or the sky (a meteor, then the shuttle while one falls) |
| Greenhouse in the rain | `greenhouse` | mist, ivy, big leaves, drops in a basin, a butterfly; touch the bulb, the plant or the water |

Every one of these last six rests under reduced motion: no flash, nobody passing, small sways.
The last one is a new value of `AvatarScene`, only drawn here. A rooftop and a seaplane
workshop were drawn too, then removed on 2026-12-25 at the owner's request. The avatar wears the pink hoodie or one of three
costumes: Batman, RoboCop, the Singularity (`AvatarCostume.drawn`); no other clothes are drawn.
A stored costume that is not drawn shows the hoodie (`costume.onStage`).
The enums keep all their values (stored chats stay readable). What the app offers is
`AvatarScene.drawn` (all ten now). A stored scene that is not drawn shows the
campfire (`scene.onStage`), which is also the new default.

## View model `Ghibli`

Numbers: `lookX lookY roll gazeX gazeY` (-1..1, x to the right of the screen, **y
down**), `blink` (-1 open, 1 closed), `brow`, `browTilt` (-1..1, 1 worried, -1 angry), `bendL`
`bendR` (-1..1, the corners of the mouth, 1 up), `viseme` (`Viseme.index`, the
same order), `fire`, `vent`, `feu*`, `hibou_*`, `avatar_*` (the lives write these),
`bgRefuge`, `bgSalon` (0..1, the hut covers the campfire, the living room
covers both), `bgTrain` (0..1, covers them all), `lumiereGauche` (0..1, the light on
the avatar comes from the left instead of the right), `salonLampe`, `salonHalo`,
`salonChat*`, `salonQueue0-2`, `salonFen0-5` (the living room's life writes these),
`trainCiel trainNuages trainCote trainViaduc trainRive trainPoteaux` (0..1, wraps:
how far each depth of the landscape has slid, one turn = one length of its strip),
`trainRideau` (0 tied back, 1 to 3 on the way, 4 drawn; whole numbers only),
`trainJour` (0..1, the daylight that enters: 0 behind drawn curtains), `trainTunnel`
(0..1, where the tunnel is: 0 not here yet, 1 gone by), `trainNoir` (0..1, how dark the
compartment is), `trainSecousse` (0..1, how much the train rocks the small things)
(the train's life writes these),
`bgFeu` (0 only when the living room or the train is alone on screen),
`cadre` (artboard px, moves the place sideways on narrow screens), `light` (1),
`rimA`, `zoom` (1), `camX` (416), `camY` (624), `parallax`, `nuit`, `gust`,
`flambe` (leave them alone). Boolean `wave`. Colours `cLit`, `cShade`,
`cRim`. Triggers `braisesA`, `braisesB`.

The hut (`HutLife` writes these): `foyer_image` (whole numbers, 0 to 71: the drawing of
the flame, the loop then the flare), `foyer_s` (its height, about 1), `foyer_p` (its lean,
radians), `foyer_feu` (0..1, how much the hearth lights the room), `foyer_bouilloire` (the
kettle's swing, radians), `foyer_vapeur` (0..1), `foyer_rafale` (0..1, where the gust is),
`foyer_voile` (0..1, the snow it raises), `foyer_lanterne` (0..1), `foyer_e0..11` + `x`,
`y`, `o` (sparks). `vapeurImage` (whole numbers, 0 to 23) is the drawing of the steam,
shared with the café. The light on the avatar follows `feuX`, `feuY`.

The six later places. Each has its opacity (`bg*`, 0..1) and is written by its own life,
only while it shows. Unless said otherwise a number goes from 0 to 1; those that say
"phase" wrap. `pluieA`, `pluieB` (phases) are the rain of the library, the café and the
greenhouse. The exact range of each is checked by `places_life_test.dart`.

| Place | Numbers |
| --- | --- |
| Library `bgBiblio` | `biblioLampe`, `biblioHalo` (the lamp), `biblioNuagesA`, `biblioNuagesB` (phases), `eclair` (the flash), `foudreVue` and `foudre` (0, 1, 2: which bolt), `biblioHeure`, `biblioMinute` (one turn of each hand), `biblioBalancier` (-1..1) |
| Café `bgCafe` | `cafeNuagesA`, `cafeNuagesB` (phases), `cafePassant` (where the passer-by is), `cafePassantPas`, `cafeBuee0` to `23` (the fog, one square each), `cafeTasse`, `cafeCoule`, `cafePlein`, `cafeServie`, `cafeFumet`, `cafeVapeur` (the espresso), `cafeChatSouffle`, `cafeLampes`, `cafeReverbere` |
| Beach `bgPlage` | `plageNuagesA` to `C` (phases), `plageVague` (0..1.5), `plageVagueB`, `plageMouille` (wet sand), `plageOiseaux`, `plageMouette` (1 on its post), `plageMouetteTete`, `plageMouetteCorps`, `plageVol` (1 in flight), `plageVolX`, `plageVolY` (px), `plageVolTaille`, `plageVolSens`, `plageVolPente`, `plageAiles` |
| Forest `bgForet` | `foretVentA` to `C` (sways, signed), `foretRayonA`, `foretRayonB`, `foretTaches`, `foretPoussiere`, `foretLampe`, `foretOiseaux`, `foretFeuille0` to `9` + `X`, `Y`, `R`, `T` (the falling leaves), `foretEcureuil`, and + `X`, `Y`, `R`, `Pose` (0, 1, 2), `Sens`, `Queue`, `Souffle` |
| Spaceship `bgVaisseau` | `vaisseauNuit` (the cabin's lamps out), `vaisseauLampes`, `vaisseauEtoiles`, `vaisseauNuages` (phase), `vaisseauMeteore`, `vaisseauMeteoreImage` (0 to 19), `vaisseauMeteoreX` (px), `vaisseauNavette`, `vaisseauNavetteY` (where the shuttle is), `vaisseauJet` (0 to 7), `vaisseauSoleil`, `vaisseauSoleilX`, `vaisseauSoleilY`, `vaisseauEclat` (the sun), `vaisseauBond`, `vaisseauTraits` (the rush), `vaisseauChaine` (radians), `vaisseauChaineY` (px), `vaisseauFougere` (radians), `vaisseauRadio` |
| Greenhouse `bgSerre` | `serreAmpoule` (the bulb), `serreLampe`, `serreBrumeA`, `serreBrumeB`, `serreLierre` (-1..1), `serreFeuilleA` to `C`, `serrePot` (radians), `serreGoutte`, `serreGoutteY`, `serreOndeA`, `serreOndeB` (the drop and its rings), `serrePapillonX`, `Y` (px), `R`, `serreAiles` |

Costumes (the costume's life writes these): `tenue_corps` (0 the hoodie, 1 Batman, 2
RoboCop; whole numbers only), `tenue_robot`, `tenue_espace` (1 while RoboCop, the
Singularity is worn, else 0: what is hidden is not computed), `tenue_visage` (1, 0 under
a mask or a helmet: the light on the hair and the neck), `tenue_voix` (0..1, how much the
costume glows with the voice), `tenue_balayage` (-1..1, where the light is in the visor),
`tenue_voyant` (0..1, how bright it is), `tenue_reflet` (-1..1, a sheen that crosses
RoboCop's chest or Batman's emblem, -1 off), `lunettes_reflet` (-1..1, a glint that
crosses the glasses, -1 off), `tenue_bras_g`, `tenue_bras_d` (-1..1), `tenue_cape_g`, `tenue_cape_d`
(-1..1, positive to the right of the screen), `tenue_halo` (0..1), `tenue_derive_x`,
`tenue_derive_y` (-1..1, the starry sky slides inside the outline), `tenue_etoiles0-2`
(0..1, three groups of stars twinkle).

The Singularity replaces the place's light on the avatar: lit 2C208F, shade 8A80D8, rim
FF5AE6 at 0.8. The other costumes take the place's light.

`parallax` is always 0: the place never follows the head (the owner saw it and
found it strange).

Light per place (lit, shade, rim, rim strength):

| Place | `cLit` | `cShade` | `cRim` | `rimA` |
| --- | --- | --- | --- | --- |
| Campfire | written by the fire's life | | | |
| Hut | FFC1A6 | 6B9FF8 | FFB060 | 0.76 |
| Living room, lamp on | F8DCCA | 8496C0 | FFB468 | 0.72 |
| Living room, lamp off | 8290C8 | BCC2E0 | 5C88D8 | 0.62 |
| Train, daylight | FFF6EE | F4E8E2 | FFFFFF | 0.45 |
| Train, curtains drawn | E8CCB2 | C8ACA2 | FFE2B8 | 0.20 |
| Train, tunnel | B29A86 | 9690A6 | FFD9A0 | 0.12 |
| Library, lamp on | F6D3B2 | 7A83AE | FFC272 | 0.74 |
| Library, lamp off | 7F90C6 | B2BCE2 | 6F96E0 | 0.34 |
| Library, lightning | E2ECFF | 8FA2D4 | F4F8FF | 1 |
| Café | F9DAB8 | 8E86AC | FFC884 | 0.68 |
| Beach | FFF7E8 | A6B8DC | FFF2CC | 0.60 |
| Forest cabin | F4F2CE | 7F9E94 | FFF0B0 | 0.66 |
| Spaceship, lamps on (from the left) | F7D9BE | 7C8CBA | FFC284 | 0.68 |
| Spaceship, lamps out | 7591C4 | A0BCE4 | 7CCBF4 | 0.62 |
| Greenhouse, bulb on | F1E6C6 | 7C9E92 | FFDC98 | 0.66 |
| Greenhouse, bulb off | B4CFBE | 6F8E90 | C2EAD4 | 0.42 |

A change of place is a cross-fade: `w1` goes to 1 for the hut, `w3` for
the living room, `w4` for the train, all eased at 6 per second. On the way to
the living room `w1` stays where it is, and on the way out it is set at
once: the place underneath never changes in view. The train does the same over all of them. Colours and
`rimA` go from the fire's to the hut's by `w1`,
then to the living room's by `w3`, then to the train's by `w4`.
The six later places come after the train in the same way, one over the other
(`StageLife._covers`): each mixes its light over what is under it, and what is fully
covered is not drawn.
`bgRefuge` = `w1`, `fire` x (1 - `w3`) x (1 - `w4`), `bgSalon` = `w3`, `lumiereGauche` = `w3` x (1 - `w4`), `bgTrain` = `w4`.

`cadre` = the campfire's slide x how much of it shows + the hut's slide x how much of it shows, the other places do not move. With `cut` = max(0, (832 - visible) / 2), where `visible` is the width of the artboard on screen, the campfire slides by -min(80, cut x 0.62) and the hut, whose hearth is at the right edge of the picture, by -min(150, cut x 1.08).

## Dart

- **Life** (`avatar/domain/services/stage_life/`, pure Dart): `StageLife.step(dt,
  place, acting)` returns a `StageLifeFrame` with all the values, triggers and
  sounds. Inside: the fire, then the owl, then the hut, the living room
  and the train (only while they show), then the avatar's idle life (the
  order matters: they react to one another), then the acting over the idle life,
  then the place. `StageActing` is what the performance asks: while it speaks,
  or holds the head somewhere, it takes over smoothly from the idle life; breath,
  hair and cords always go on.
- **View** (`avatar/presentation/widgets/rive/rive_stage_view.dart`): replaces
  `RiveSceneView` + `JourneyLayer` + `RiveAvatarView` on the home stage and in
  the lab. Runs the `FacePerformer`, the `HeadMotionSolver` and the `StageLife` on
  Rive's tick, writes the frame, maps touches, reports the mouth.
- **Costumes** (`stage_life/costume_life.dart`, runs last, over the finished frame): a
  change darkens the avatar (0.22 s), swaps, and brings the light back (0.45 s). RoboCop's
  head goes from pose to pose and holds, with a motor sound on the wide moves; it never
  tilts. Batman's cape follows the wind. The Singularity surges every 7 to 14 s. Under
  Batman or RoboCop the drawn salute is replaced by a nod and a small move of the costume.
- **Framing**: `StageFraming` describes the new artboard (832 x 1248, cover,
  centred). Mouth at rest: centre (423, 752), node `mouth_t`; the head at rest is the box (323, 535) to (521, 802).
- **Change of place**: the cubit's cross-fade path for everyone (no walk, no
  threshold, no fade to a plain colour): the state changes, the view cross-fades,
  `onSceneShown` fires when the new place is alone on screen.
- **Gestures**: `wave` is drawn (2.1 s). `nod`, `headshake`, `think` and `laugh` are
  head moves. Others end at once. Each always answers `gesture_done`. The LLM is
  offered only those five.
- **Sounds**: beds `bed_fire.wav` (0.080) and `bed_crickets.wav` (0.12) at the
  campfire, the fire alone at the hut (x 0.6), `bed_city.wav`
  (0.036) in the living room, `bed_train.wav` (0.045) in the train, cross-faded with
  `bed_tunnel.wav` (0.050) inside the tunnel, all halved while the voice speaks; one-shots `owl_0`
  (0.45), `embers_0`, `embers_1` (0.8), `lamp_0`, `purr_0`, `curtain_0` (0.6), `cloth_*`
  on a change of costume, `servo_0`, `servo_1` (0.3) for RoboCop's neck. The beds
  are quiet on purpose, like the old ones: they never compete with the voice. The
  later places have one bed each (`AmbientBedService.placeBeds`) and their own one-shots
  (`FoleyService.variants`): thunder, chime, steam, wipe, gull, wings, leaves, scurry,
  switch, radio, propeller, drip. The hut has `gust_0` (0.45); its embers and its kettle
  use `embers_*` and `steam_*`.

## Left out on purpose, for now

Clothes other than the costumes, props in the hands, the walk-off and thresholds, weather, seasons and time
of day, old NPCs, drags other than stirring the fire, the scene events
that `AvatarScene.drawnEvents` does not list. Their code and files stay in the repository until the owner
has approved the new stage; nothing on the home stage uses them.
