# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Les petits dessins des details (papillons, mouettes, phalene, souris, ecureuil, chalet, avion, neige, ronds, gouttes,
passante, feuilles, etoile filante) : coupe les planches ref/details-*.webp, accorde chaque dessin a la lumiere de son
lieu, ecrit rig/assets/<lieu>-det-<nom>.webp et details.json (boites en px d'ecran autour du point d'attache).

    uv run rive/ghibli/details_prep.py [apercu.png]

Les planches viennent de Nano Banana 3 (fond transparent, a moitie de leur taille) et de Krea 2 + LoRA retro Ghibli
(feuilles, filante, gouttes). Leurs coordonnees ici sont celles de la planche entiere, 2496 x 1664."""
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image

O = os.path.dirname(os.path.abspath(__file__))
A = O + '/rig/assets/'
DENSITE = 2.5              # pixels d'image par px de scene : la scene s'affiche a environ 2
boites, apercu, poids = {}, [], 0


def planche(nom):
    im = np.asarray(Image.open(f'{O}/ref/{nom}.webp').convert('RGBA')).astype(np.float32)
    return im[..., :3], im[..., 3] / 255


def ton(col, gain=(1, 1, 1), voile=None, k=0., sat=1.):
    """Accorde a un lieu : saturation, gain par couleur, puis un voile d'air (la couleur du lointain)."""
    g = (col @ np.array([.3, .59, .11], np.float32))[..., None]
    col = (g + (col - g) * sat) * np.array(gain, np.float32)
    return col if voile is None else col * (1 - k) + np.array(voile, np.float32) * k


def sauve(lieu, nom, col, a, attache, e, zone=None, r=2, retourne=False, q=88, tour=0, seul=False):
    """`attache` : le point (px de planche) qui sera a (0,0) ; `e` : taille d'un px de planche a l'ecran ; `r` : px de
    planche par px du fichier ; `zone` : ne garder que ce qui est la (x0, y0, x1, y1) ; `seul` : que la plus grande tache (le dessin d'a cote depasse)."""
    global poids
    H, W = a.shape
    if zone:
        m = np.zeros_like(a)
        x0, y0, x1, y1 = (int(v / r) for v in zone)
        m[max(0, y0):y1, max(0, x0):x1] = 1
        a = a * m
    if seul:
        n, lab, st, _ = cv2.connectedComponentsWithStats((a > .03).astype(np.uint8))
        a = a * (lab == 1 + st[1:, 4].argmax())
    ax, ay = attache[0] / r, attache[1] / r
    if tour:
        M = cv2.getRotationMatrix2D((ax, ay), tour, 1)
        a = cv2.warpAffine(a, M, (W, H), flags=cv2.INTER_CUBIC)
        col = cv2.warpAffine(col, M, (W, H), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
        a = np.clip(a, 0, 1)
    ys, xs = np.where(a > .03)
    x0, y0, x1, y1 = xs.min() - 1, ys.min() - 1, xs.max() + 2, ys.max() + 2
    x0, y0 = max(0, x0), max(0, y0)
    c, al = np.clip(col[y0:y1, x0:x1], 0, 255), np.clip(a[y0:y1, x0:x1], 0, 1)
    # la couleur voyage multipliee par l'opacite : pas de lisere en reduisant
    k = e * r * DENSITE
    t = (max(2, round((x1 - x0) * k)), max(2, round((y1 - y0) * k)))
    mode = cv2.INTER_AREA if k < 1 else cv2.INTER_CUBIC
    p, al2 = cv2.resize(c * al[..., None], t, interpolation=mode), np.clip(cv2.resize(al, t, interpolation=mode), 0, 1)
    pleine = cv2.resize(c, t, interpolation=mode)
    c = np.where((al2 > .02)[..., None], p / np.maximum(al2, .02)[..., None], pleine)
    b = [(x0 - ax) * r * e, (y0 - ay) * r * e, (x1 - ax) * r * e, (y1 - ay) * r * e]
    if retourne:
        c, al2, b = c[:, ::-1], al2[:, ::-1], [-b[2], b[1], -b[0], b[3]]
    im = Image.fromarray(np.dstack([np.clip(c, 0, 255), al2 * 255]).astype(np.uint8))
    f = f'{lieu}-det-{nom}'
    im.save(A + f + '.webp', quality=q, method=6, alpha_quality=90)
    boites[f] = [round(float(v), 2) for v in b]
    poids += os.path.getsize(A + f + '.webp')
    apercu.append(im)


for f in os.listdir(A):
    if '-det-' in f:
        os.remove(A + f)

# ---- papillons (attache : le corselet) et phalenes (meme place, l'oeil sert de repere)
col, a = planche('details-papillons')
ORANGE = ((270, 562), (668, 562), (1025, 578), (1415, 597), (1800, 605), (2235, 545))
BLEU = ((272, 1175), (670, 1175), (1030, 1187), (1418, 1207), (1808, 1217), (2240, 1157))
COLONNES = (0, 465, 900, 1290, 1660, 2015, 2496)
for nom, pts, y0, y1, e in (('papillon', ORANGE, 300, 760, .088), ('azure', BLEU, 930, 1360, .066)):
    for i, p in enumerate(pts):
        sauve('forestCabin', f'{nom}-{i}', ton(col, (.97, .98, .86), sat=.9), a, p, e, (COLONNES[i], y0, COLONNES[i + 1], y1))
col, a = planche('details-oiseaux')
PHALENE = (178, 582, 984, 1400, 1808, 2220)
CP = (0, 425, 890, 1310, 1650, 2080, 2496)
for lieu, e, gain in (('salon', .066, (1.02, .93, .74)), ('greenhouse', .062, (1.02, .97, .82))):
    for i, x in enumerate(PHALENE):
        sauve(lieu, f'phalene-{i}', ton(col, gain, sat=.85), a, (x + 50, 1190), e, (CP[i], 960, CP[i + 1], 1400))

# ---- les mouettes, bec a gauche ; dans la foret, le meme vol en ombre d'oiseau sombre, tourne vers la droite
CM = (0, 440, 800, 1277, 1660, 2085, 2496)
BEC = (54, 461, 872, 1281, 1690, 2102)
nuit = np.array([44, 74, 58], np.float32) + (col @ np.array([.3, .59, .11], np.float32))[..., None] * np.array([.17, .2, .13], np.float32)
for lieu, nom, c, e, ret in (('train', 'mouette', ton(col, (.86, .90, .92), (120, 160, 160), .22, .8), .092, False),
                             ('beach', 'mouette', ton(col, (1, .99, .96), (150, 196, 206), .22, .9), .125, False),
                             ('forestCabin', 'oiseau', nuit, .07, True)):
    for i, x in enumerate(BEC):
        # la planche se chevauche de peu entre deux dessins : chaque dessin est sa propre tache
        x0, x1 = CM[i], CM[i + 1]
        sauve(lieu, f'{nom}-{i}', c, a, (x + 170, 500), e, (x0 - 60, 100, x1 + 60, 800), retourne=ret, seul=True)

# ---- la souris, sous l'etagere : attache au bord des livres, entre ses pattes
col, a = planche('details-souris')
SOURIS = ((452, 727), (1213, 727), (2063, 727), (452, 1540), (1253, 1540), (2055, 1540))
for i, (x, y) in enumerate(SOURIS):
    sauve('library', f'souris-{i}', ton(col, (.60, .54, .47), sat=.85), a, (x, y), .031, (x - 425, y - 700, x + 425, y + 50))

# ---- l'ecureuil : attache entre ses pattes, retourne vers la droite (l'app le retourne) ; sa queue est a part
col, a = planche('forestCabin-ecureuil')
roux = ton(col, (.93, .90, .80), (92, 112, 62), .08, .84)
E = .13
for nom, p, z in (('assis', (375, 742), (100, 100, 620, 830)), ('grignote', (2035, 747), (1720, 100, 2496, 830)),
                  ('ramasse', (1165, 1478), (850, 940, 1705, 1520)), ('saute', (2060, 1440), (1665, 980, 2496, 1520))):
    sauve('forestCabin', 'ecureuil-' + nom, roux, a, p, E, z, retourne=True, seul=True)
sauve('forestCabin', 'ecureuil-queue', roux, a, (1195, 715), E, (1080, 90, 1520, 760), retourne=True, seul=True)

# ---- le chalet et l'avion
col, a = planche('details-chalet-avion')
sauve('refuge', 'chalet', ton(col, (.90, .95, .97), (120, 164, 176), .10), a, (590, 915), .066, (150, 600, 1100, 1150))
sauve('salon', 'avion', ton(col, (.92, 1, 1.08), (24, 52, 92), .12), a, (1860, 800), .075, (1450, 600, 2300, 950))

# ---- la neige soulevee par le vent (attache : la crete), les ronds dans l'eau (attache : leur centre)
col, a = planche('details-effets')
for i, x in enumerate((25, 432, 842, 1258, 1674, 2090)):
    sauve('refuge', f'neige-{i}', ton(col, (.98, .98, .98)), a, (x, 518), .15, (x - 25, 300, min(2496, x + 405), 560))
for i, x in enumerate((209, 624, 1039, 1454, 1870, 2285)):
    sauve('cafe', f'rond-{i}', ton(col, (.93, 1.0, 1.08), sat=.8), a, (x, 1239), .075, (x - 205, 1150, x + 205, 1320))

# ---- la passante d'en face, dans la lumiere de sa piece (attache : le bas, au milieu)
col, a = planche('details-passante')
for i, x in enumerate((235, 635, 1030, 1420, 1885, 2290)):
    sauve('cafe', f'passante-{i}', ton(col, (1.05, 1, .95), (206, 186, 140), .16), a, (x, 1130), .064, (x - 212, 480, x + 212, 1140))

# ---- les feuilles, sur leur papier : le fond est la couleur du coin
col, _ = planche('details-feuilles')
ecart = np.abs(col - np.median(col[:40].reshape(-1, 3), 0)).max(2)
plein = cv2.GaussianBlur((ecart > 34).astype(np.float32), (0, 0), 1.1)
n, lab, st, cen = cv2.connectedComponentsWithStats((plein > .5).astype(np.uint8))
feuilles = sorted((i for i in range(1, n) if st[i, 4] > 3000), key=lambda i: (cen[i][1] > 512, cen[i][0]))
assert len(feuilles) == 8, len(feuilles)
for j, i in enumerate(feuilles):
    x, y, w, h, _ = st[i]
    m = cv2.dilate((lab == i).astype(np.uint8), np.ones((3, 3), np.uint8)) * np.clip((plein - .35) / .5, 0, 1)
    sauve('forestCabin', f'feuille-{j}', ton(col, (.95, .97, .85), sat=.95), m, (x + w / 2, y + h / 2), .1, r=1)
    if j == 0:                                                  # celle avec laquelle l'avatar joue : doree, on la suit des yeux
        sauve('forestCabin', 'feuille-jeu', ton(col, (1.95, 1.3, .7), sat=.7), m, (x + w / 2, y + h / 2), .1, r=1)

# ---- ce qui est peint en clair sur noir : la lumiere devient l'opacite
def lumineux(col, bas, haut):
    m = col.max(2)
    a = np.clip((m - bas) / (haut - bas), 0, 1)
    return np.clip(col / np.maximum(a, .25)[..., None], 0, 255) * .5 + np.clip(col * 1.1, 0, 255) * .5, a


col, _ = planche('details-gouttes')
c, a = lumineux(cv2.GaussianBlur(col, (0, 0), .8), 30, 215)
H, W = a.shape
bas = np.linspace(0, H, H, dtype=np.float32)[:, None]
a = a * np.clip((bas - 60) / 420, 0, 1) ** 1.3                  # la trainee s'efface vers le haut
for j, x in enumerate((105, 268, 432)):
    for lieu in ('library', 'cafe'):
        sauve(lieu, f'goutte-{j}', c, a, (x, 580), .1, (x - 60, 0, x + 60, 640), r=1)
col, _ = planche('details-filante')
c, a = lumineux(col, 34, 190)
yy, xx = np.mgrid[:H, :W].astype(np.float32)
tete, angle = (212, 764), np.deg2rad(43)
u = (xx - tete[0]) * np.cos(angle) - (yy - tete[1]) * np.sin(angle)
v = (xx - tete[0]) * np.sin(angle) + (yy - tete[1]) * np.cos(angle)
a = a * np.clip((60 + .13 * np.maximum(u, 0) - np.abs(v + .02 * u)) / 24, 0, 1) * np.clip((1010 - u) / 760, 0, 1) ** 1.2 * np.where(u < 40, np.clip((78 - np.hypot(u, v)) / 50, 0, 1), 1)
grand = 1500                                                    # de la place pour la tourner a plat
C, B = np.zeros((grand, grand, 3), np.float32), np.zeros((grand, grand), np.float32)
C[300:300 + H, 300:300 + W], B[300:300 + H, 300:300 + W] = c, a
sauve('feu', 'filante', ton(C, sat=.75), B, (tete[0] + 300, tete[1] + 300), .125, r=1, tour=-43)

json.dump(boites, open(O + '/details.json', 'w'), indent=0)
print(len(boites), 'dessins', poids // 1024, 'ko')
if len(sys.argv) > 1:
    W = 1800
    toile, x, y, h = Image.new('RGBA', (W, 1500), (84, 116, 122, 255)), 4, 4, 0
    for im in apercu:
        if x + im.width > W:
            x, y, h = 4, y + h + 6, 0
        toile.alpha_composite(im, (x, y))
        x, h = x + im.width + 8, max(h, im.height)
    toile.crop((0, 0, W, y + h + 6)).convert('RGB').save(sys.argv[1])
