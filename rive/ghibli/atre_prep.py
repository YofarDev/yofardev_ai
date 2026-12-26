# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""La flamme de l'atre du refuge, calculee comme celle du feu de camp (feu3_prep.py) mais large et basse : trois langues
qui lechent le ventre de la bouilloire. 12 images par seconde, dessinee deux fois trop grande puis reduite de moitie.
Sortie : atre.json (boucle puis flambee) et lib/features/avatar/domain/services/stage_life/hearth_frames.dart.
uv run atre_prep.py [--essai]   (--essai : seulement la planche rig/build/film/atre.png, une image sur trois)"""
import json
import os
import sys

import cv2
import numpy as np

import feu3_prep as p

p.FPS, p.NB, p.NF, p.F0 = 12, 48, 24, 0
p.T = p.NB / p.FPS
p.X, p.Y = np.arange(-210, 210, p.PAS, 'f4'), np.arange(-14, 460, p.PAS, 'f4')
#            x   largeur vie  graine
p.FILETS = [(-128, 13, .34, 11), (-108, 21, .52, 2), (-86, 24, .64, 13), (-62, 18, .44, 4), (-36, 24, .60, 5), (-12, 33, .86, 6),
            (14, 38, 1.00, 7), (38, 31, .84, 18), (62, 21, .54, 9), (86, 25, .70, 10), (108, 21, .56, 21), (128, 13, .36, 12)]
LANGUES = np.array([-96., 8., 100.])      # la ou l'air aspire rassemble les filets
SERRE = np.array([58., 66., 58.])


def vitesse(x, y, t, e):
    monte = (150 + 230 * (1 - np.exp(-y / 120))) * (1 + .30 * e)
    g = np.clip(y / 120, 0, 1) - .40 * np.clip((y - 190) / 170, 0, 1)
    vx = sum(A * np.sin(p.TAU * y / L - p.TAU * n * t / p.T + f + dx * x) for n, L, A, f, dx in p.ONDES) * g
    # chaque filet va vers sa langue ; les langues penchent un peu vers le milieu en montant
    w = np.exp(-((np.asarray(x)[..., None] - LANGUES) / SERRE) ** 2) + 1e-6
    but = (w * LANGUES).sum(-1) / w.sum(-1)
    vx = vx - (x - but) * (.15 + 1.5 * np.clip((y - 30) / 120, 0, 1)) - x * .22 * np.clip((y - 60) / 160, 0, 1)
    return vx, monte + 36 * np.sin(p.TAU * 4 * t / p.T + x * .05) * g


p.vitesse = vitesse
_trace = p.trace
# montree moitie moins grande : les plis trop fins pour se voir sont gommes, et les gouttes minuscules aussi
p.trace = lambda F, mini: _trace(cv2.GaussianBlur(F, (0, 0), 1.7), mini * 2.2)


def planche(ims, nom):
    from PIL import Image, ImageDraw
    import re
    W, H = 420, 480
    toutes = []
    for im in ims:
        v = Image.new('RGB', (W, H), '#5a2c22')
        for d, c in zip(im['d'], ('#F2902C', '#FBC254', '#FEEDB8')):
            for sous in d.split('Z'):
                P = []
                for k, q in re.findall(r'([MLC])([^MLC]+)', sous):
                    q = np.array(q.split(), 'f8').reshape(-1, 2)
                    if k == 'C':
                        u = np.linspace(0, 1, 9)[1:, None]
                        P += list((1 - u) ** 3 * P[-1] + 3 * (1 - u) ** 2 * u * q[0] + 3 * (1 - u) * u * u * q[1] + u ** 3 * q[2])
                    else:
                        P.append(q[0])
                if len(P) > 2: ImageDraw.Draw(v).polygon([(a + W / 2, b + H - 20) for a, b in P], fill=c)
        toutes.append(v.resize((W // 2, H // 2), 1))
    f = Image.new('RGB', (W // 2 * 8, H // 2 * -(-len(toutes) // 8)))
    for i, v in enumerate(toutes): f.paste(v, (i % 8 * W // 2, i // 8 * H // 2))
    f.save(nom)


def tables(ims):
    B = ims[:p.NB]
    moy = lambda k: sum(i[k] for i in B) / p.NB
    L = lambda nom, v: f'const List<double> {nom} = <double>[\n' + ''.join(f'  {q:.2f},\n' for q in v) + '];\n'
    clair = [.6 * i['aire'] / moy('aire') + .4 * i['clair'] / moy('clair') for i in ims]
    with open(p.O + '/../../lib/features/avatar/domain/services/stage_life/hearth_frames.dart', 'w') as f:
        f.write('// Written by rive/ghibli/atre_prep.py: do not edit by hand.\n\n'
                "/// The drawings of the hut's fire: a loop, then the flare a touch starts (it\n/// begins with the loop and ends in it).\n")
        for nom, v in (('hearthFramesPerSecond', p.FPS), ('hearthLoopFrames', p.NB), ('hearthFlareFrames', p.NF)): f.write(f'const int {nom} = {v};\n')
        f.write("\n/// How bright each drawing is (1: the loop's mean), the flare after the loop.\n" + L('hearthFrameGlow', clair))
        f.write('\n/// How far its top leans to the side, in artboard px.\n' + L('hearthFrameLean', [i['x'] / 2 for i in ims]))


if __name__ == '__main__':
    essai = '--essai' in sys.argv
    ims = p.tout(3 if essai else 1)
    n = [sum(i['n']) for i in ims]
    print('sommets par image', min(n), sum(n) // len(n), max(n), '| hauteur', *(round(v) for v in np.percentile([i['haut'] for i in ims], (0, 50, 100))))
    os.makedirs(p.O + '/rig/build/film', exist_ok=True)
    planche(ims, p.O + '/rig/build/film/atre.png')
    if not essai:
        json.dump([dict(d=i['d']) for i in ims], open(p.O + '/atre.json', 'w'))
        tables(ims)
