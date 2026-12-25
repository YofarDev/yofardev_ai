#!/bin/sh
# Rebuilds every launcher icon of the app from the masters in this folder.
set -eu
cd "$(dirname "$0")/../../.."
tool="$HOME/.claude/skills/app-icon/scripts/icon_tool.py"
src=assets/icon/src

uv run --with pillow "$src/make_icon.py"
uv run "$tool" export --icon "$src/icon.png" --fg "$src/android_fg.png" \
  --bg '#E98EA4' --mono "$src/android_mono.png" --out assets/icon
# iOS dark and tinted use the full-size bubble, not the shrunk Android layer
uv run --with pillow python - <<'PY'
from PIL import Image, ImageOps

symbol = Image.open("assets/icon/src/ios_symbol.png").convert("RGBA")
symbol.save("assets/icon/ios_dark.png")
grey = ImageOps.grayscale(symbol.convert("RGB"))
Image.merge("RGBA", (grey, grey, grey, symbol.getchannel("A"))).save("assets/icon/ios_tinted.png")
PY

dart run flutter_launcher_icons

uv run --with pillow python - <<'PY'
from PIL import Image

maskable = Image.open("assets/icon/src/web_maskable.png")
for size in (192, 512):
    maskable.resize((size, size), Image.LANCZOS).save(f"web/icons/Icon-maskable-{size}.png")
PY
# flutter_launcher_icons writes a second colour file and breaks an Xcode setting
rm -f android/app/src/main/res/values/colors.xml
sed -i '' 's/\(ASSET_SYMBOL_EXTENSIONS = \)AppIcon;/\1YES;/' ios/Runner.xcodeproj/project.pbxproj
