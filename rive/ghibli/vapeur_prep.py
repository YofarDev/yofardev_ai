# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""La vapeur d'une bouilloire ou d'une tasse, calculee puis tracee image par image comme la flamme (feu3_prep.py).
Des bouffees partent du bec sans arret, montent dans un air qui ondule, s'etalent et s'effilochent ; deux seuils donnent
le voile et son coeur. L'air et les bouffees sont periodiques : la boucle se referme.
Sortie : vapeur.json (24 dessins, 10 par seconde, pied en 0 0, vers le haut sur 240 px).
uv run vapeur_prep.py   (planche : rig/build/film/vapeur.png)"""
import json
import os
import re

import cv2
import numpy as np

import feu3_prep as p

IPS, NB, AGE = 10, 24, 2.7                 # images par seconde, images, age maximal d'une bouffee
T, TAU, DT, N = NB / IPS, 2 * np.pi, 1 / 60, 420
p.PAS = 2.
p.X, p.Y = np.arange(-116, 116, p.PAS, 'f4'), np.arange(-10, 262, p.PAS, 'f4')
#        tours, longueur d'onde, px/s, phase
ONDES = [(1, 190, 34, .4), (2, 118, 30, 2.6), (3, 74, 20, 4.4), (4, 52, 11, 1.1)]
r = np.random.default_rng(4)


def bouffees(t):
    """position, taille et densite de chaque bouffee vivante a l'instant t."""
    age = (np.arange(N) + .5) / N * AGE
    ne = t - age
    x, y = 1.5 * np.sin(TAU * 3 * ne / T), np.zeros(N)
    pas = int(AGE / DT)
    for k in range(pas):
        vit = k * DT < age
        tt = ne + k * DT
        g = np.clip(y / 70, 0, 1)
        vx = sum(A * np.sin(TAU * y / L - TAU * n * tt / T + f) for n, L, A, f in ONDES) * g - x * .25
        vy = 112 * np.exp(-k * DT * .28) + 10 * np.sin(TAU * 2 * tt / T + y * .04)
        x, y = x + vx * DT * vit, y + vy * DT * vit
    debit = .78 + .34 * np.sin(TAU * 2 * ne / T + .6) + .22 * np.sin(TAU * 5 * ne / T + 2)
    return x, y, 3.4 + 8.6 * (age / AGE) ** .8, np.clip(debit, .1, 1.4) * (1 - (age / AGE) ** 2.6)


def dessin(i):
    x, y, s, d = bouffees(i / IPS)
    F = np.zeros((len(p.Y), len(p.X)), 'f4')
    for a, b, c, e in zip(x, y, s, d):
        F += e / c ** 1.05 * np.exp(-((p.X - a) ** 2 + (p.Y[:, None] - b) ** 2) / (2 * c * c))
    # le grain de l'air qui monte dechire les bords
    grain = sum(np.sin(TAU * (p.X * ux + p.Y[:, None] * uy) - TAU * n * i / NB + f) for ux, uy, n, f in ((.021, .031, 2, 0), (-.034, .043, 3, 2), (.052, .062, 5, 4)))
    F *= 1 + .10 * grain * np.clip(p.Y[:, None] / 90, 0, 1)
    F = cv2.GaussianBlur(F, (0, 0), 1.6)
    return [p.en_d(p.trace(F - k, 60)) for k in SEUILS]


SEUILS = (.62, 1.45)

if __name__ == '__main__':
    ims = [dessin(i) for i in range(NB)]
    print('sommets', [sum(d.count(c) for d in im for c in 'CL') for im in ims])
    json.dump(ims, open(p.O + '/vapeur.json', 'w'))
    from PIL import Image, ImageDraw
    f = Image.new('RGB', (232 * 12, 270 * 2), '#3a2620')
    for i, im in enumerate(ims):
        v = f.crop((0, 0, 232, 270)); v.paste('#3a2620', (0, 0, 232, 270))
        for d, c in zip(im, ('#8d7a72', '#cfc2b8')):
            for sous in d.split('Z'):
                P = []
                for k, q in re.findall(r'([MLC])([^MLC]+)', sous):
                    q = np.array(q.split(), 'f8').reshape(-1, 2)
                    if k == 'C':
                        u = np.linspace(0, 1, 9)[1:, None]
                        P += list((1 - u) ** 3 * P[-1] + 3 * (1 - u) ** 2 * u * q[0] + 3 * (1 - u) * u * u * q[1] + u ** 3 * q[2])
                    else:
                        P.append(q[0])
                if len(P) > 2: ImageDraw.Draw(v).polygon([(a + 116, b + 260) for a, b in P], fill=c)
        f.paste(v, (i % 12 * 232, i // 12 * 270))
    f.save(p.O + '/rig/build/film/vapeur.png')
