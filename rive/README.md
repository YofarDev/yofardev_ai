# Rive sources

Everything in `assets/rive/` is generated from here. Don't edit the `.riv` files by hand.

```bash
rive/ghibli/build.sh            # the stage: places and avatar (needs uv and myotion)
./scripts/frive.sh              # the UI kit, its checks (needs uv and the Rive CLI 1.8.x)
```

| Path | What it is |
|---|---|
| `CONTRACT.md` | Names shared with the app. |
| `CHANGELOG.md` | One line per change to the files, older files included. |
| `ghibli/` | Sources of `stage.riv`: painted layers, modules, preparation scripts ([README](ghibli/README.md)) |
| `ui_kit/` | Generated RML of `ui_kit.riv`, committed so diffs show what changed |
| `tools/gen_ui_kit.py` | UI kit generator → `ui_kit/ui_kit.rml` (ComposerOrb, StatusGlow, ToolIcon, Toggle, Mark) |
| `tools/review_ui_kit.py` | UI kit contact sheets and proofs → `ui_kit/review/` |
| `tools/check_contract.py` | Checks `ui_kit.riv` and the posters against `CONTRACT.md` |
| `tools/rml.py` | Tiny RML builder (deterministic ids) |
| `tools/gen_foley.py` | Synthesised sounds → `assets/foley/` (tests in `tools/tests/`) |
| `tools/frame_cost_table.py` | Table of a frame-cost run |

How the UI kit is wired: no listeners or events (the app owns taps). Each element has its own pose layer
(`Mic`, `Arrow`, `Stop`, `Dots`, `Listen`, `Disc`, …) with one static pose per enum value; transitions
between poses carry cubic interpolators (overshoot on the way in, quick ease-in on the way out), so any
state can follow any other without a pop. Every transition has a `reduceMotion` twin of ≤ 110 ms, and
ambient loops sit in gate layers whose conditions include `reduceMotion == false`. Colours are
`SolidColor` binds to the artboard's view-model colours; StatusGlow and the Mark halo use feathered
fills because a gradient stop bound to a colour loses its alpha for a frame on every colour change.
