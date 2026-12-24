#!/bin/bash
# Rebuilds assets/rive/stage.riv (needs uv and myotion).
set -euo pipefail
cd "$(dirname "$0")"
uv run -q --with scipy --with pillow --with numpy gen_feu.py
cd rig && myotion check --build -q
