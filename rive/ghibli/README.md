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
- `salon_prep.py` cuts the living room's painting (`ref/salon-large.webp`) into the
  layers `rig/assets/salon-*.webp` and `salon_boites.json`; `salon_light_prep.py`
  makes the light from the left (`light_gauche.json`) from `ref/gauche-doux.png`. Run
  by hand: `build.sh` reads their output, `modules/50_salon.py` rigs it.
- `boxes.json`, `light.json`, `ciel_boites.json`: where each layer sits, and the
  shape of the light.
- `sounds/sons.py`, `sounds/salon.py`: how the sounds of the campfire and of the
  living room in `assets/foley/` were mixed. The
  raw recordings are not kept here.

What the app writes: `docs/superpowers/specs/2026-12-24-ghibli-stage-design.md`.
