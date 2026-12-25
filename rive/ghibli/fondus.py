# /// script
# dependencies = ["pillow"]
# ///
"""Copies a bord fondu de deux images dont le bord droit se voyait dans la vitre (cafe, bibliotheque).

    uv run rive/ghibli/fondus.py      # a relancer si l'image d'origine change"""
import os

from PIL import Image

A = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'rig', 'assets', '')
for source, sortie, part in (('cafe-nuages', 'cafe-nuages-bas', .42), ('library-dehors', 'library-dehors-fondu', .2)):
    im = Image.open(A + source + '.webp').convert('RGBA')
    w, h = im.size
    n = int(h * part)
    rampe = [min(1, y / n) for y in range(h)]
    voile = Image.new('L', (1, h))
    voile.putdata([round(255 * r * r * (3 - 2 * r)) for r in rampe])
    im.putalpha(voile.resize((w, h)))
    im.save(A + sortie + '.webp', quality=86, method=6)
    print(sortie, os.path.getsize(A + sortie + '.webp'))
