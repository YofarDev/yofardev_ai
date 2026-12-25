#!/bin/bash
# Rebuilds assets/rive/stage.riv (needs uv and myotion).
set -euo pipefail
cd "$(dirname "$0")"
uv run -q --with scipy --with pillow --with numpy gen_feu.py
cd rig && myotion check --build -q
# The pictures the file only names (the places loaded on demand) are bundled
# next to it.
out=../../../assets/rive/stage
mkdir -p $out && rm -f $out/*.webp
grep -A9 '"src"' scenes/main.yaml | grep -B9 '"reference"' |
  grep -oE 'assets/[A-Za-z]+-[^"]+\.webp' | sort -u | xargs -I{} cp {} $out/
