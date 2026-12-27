# The Ghibli stage

Sources of `assets/rive/stage.riv`: painted layers (`rig/assets/`) and the Python
that rigs them into a myotion scene. Rebuild with `./build.sh` (needs `uv` and
`myotion`).

- `gen.py`: the avatar (head turn, mouth, arm), imported by `gen_feu.py`.
- `gen_feu.py`: the light on the avatar, the places, then each file of `modules/`
  (sky, fire, owl, idle life of the avatar).
- `feu3_prep.py` (`uv run feu3_prep.py`, up to 40 s): simulates the flame and traces it
  into the 126 drawings of `feu3.json` (a loop of 80, a flare of 46, 20 per second),
  and writes `stage_life/fire_frames.dart`. The two go together. `raccord.py` checks
  that the loop and the flare join. Run by hand: `build.sh` only reads `feu3.json`.
- `atre_prep.py` does the same for the hut's hearth (`atre.json`, a loop and a flare,
  and `stage_life/hearth_frames.dart`), and `vapeur_prep.py` for the steam of the kettle
  and of the café (`vapeur.json`, one loop, `drawSteam` in `life_tools.dart`).
- `deepSpace_ciel_prep.py` computes the spaceship's sky (Milky Way, aurora, meteor, sun,
  streaks, the shuttle's flame) into `rig/assets/deepSpace-ciel-*.webp` and
  `deepSpace_ciel.json`. Run it after `deepSpace_prep.py`, which clears that place's files.
- `refuge_prep.py` cuts the hut: `ref/refuge-braises.webp` (the hearth without its
  fire) and `ref/refuge-bouilloire.webp` give `bg-refuge.webp`, the logs that stand in
  front of the flame and the kettle, and `refuge.json`.
- `salon_prep.py` cuts the living room's painting (`ref/salon-large.webp`) into the
  layers `rig/assets/salon-*.webp` and `salon_boites.json`; `salon_light_prep.py`
  makes the light from the left (`light_gauche.json`) from `ref/gauche-doux.png`. Run
  by hand: `build.sh` reads their output, `modules/50_salon.py` rigs it.
- `train_prep.py` (`uv run train_prep.py`) cuts the train's painting (`ref/train.webp`)
  and its landscape and curtain drawings (`ref/train-*.webp`) into
  `rig/assets/train-*.webp` and `train_boites.json`; `modules/60_train.py` rigs them.
  Each strip of landscape is one drawing repeated, moved by a 0..1 phase: it loops on
  the length written in `train_life.dart`, so change both together.
- The six places of `modules/80_library.py` to `86_greenhouse.py`: `<place>_prep.py`
  (`uv run <place>_prep.py`, tools in `prep_outils.py`) cuts the paintings
  `ref/<place>*.webp` into `rig/assets/<place>-*.webp` and `<place>_boites.json`. Run by
  hand. The modules rig them with `decor.py`. The file only names these pictures:
  `build.sh` copies the ones it uses to `assets/rive/stage/`. To render such a place
  outside the app, give `myotion render` the folder `rig/`, not the `.riv`.
- `tenues_prep.py` cuts the costumes, drawn on green over the avatar, into
  `rig/assets/{robo,bat}-*.webp`, `espace.webp` and `tenues.json`;
  `modules/70_costumes.py` rigs them. Run by hand, in the folder of the drawings.
- `modules/88_details.py`: the small details of every place and costume. Each place has
  one loop for its rare events (48 s), one for what moves all the time (24 s) and, where
  leaves breathe, one for the meshes (16 s). Positions are the ones read on a render: the
  module undoes the 1.05 scale of the place. `fondus.py` (by hand) makes the soft-edged
  copies of two pictures whose straight edge showed through a window.
- `details_prep.py` (`uv run details_prep.py [preview.png]`) cuts the painted drawings of
  those details, `ref/details-*.webp` and the squirrel's sheet, into
  `rig/assets/<place>-det-*.webp` and `details.json`: size on screen, colour of the
  place, anchor point. `dessins.py` plays them: one drawing at a time in a solo, wing
  beats in bursts. An animal, an object or a drop is always one of these drawings, never
  a shape written in Python: hand-written shapes clashed with the paintings. Run by hand.
- `modules/90_caches.py` runs last: it puts what the avatar hides (the salute's arm and
  body, the light from the other side) in solos. At opacity 0 Rive draws nothing but
  still deforms the meshes and paths; a solo stops them. An animation that runs by
  itself in a place goes through `Decor.boucle` or `quand_visible` (`decor.py`), which
  stop it when the place is hidden.
- `boxes.json`, `light.json`, `ciel_boites.json`: where each layer sits, and the
  shape of the light.
- `sounds/costumes.py` computes RoboCop's motor. `sounds/sons.py`, `sounds/salon.py`, `sounds/train.py`,
  `sounds/decors.py`, `sounds/refuge.py`: how the sounds of the campfire, the living room, the train, the
  later places and the hut in `assets/foley/` were mixed. The
  raw recordings are not kept here.

What the app writes: `docs/superpowers/specs/2026-12-24-ghibli-stage-design.md`.
