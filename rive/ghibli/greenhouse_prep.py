# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Serre : la verriere, sa charpente a part pour que la pluie passe derriere, une feuille, le pot pendu, trois lierres."""
from prep_outils import *

base = lis('greenhouse')
F = base.shape
xx, yy = grille(F)
c = Calques('greenhouse', 'greenhouse_boites.json')
c.sauve('serre', base, box=(0, 0, 832, 1248), q=84)

# ---- la charpente et le lierre : ce qui est sombre, dans la verriere du premier plan
l = flou(base.max(2), .7)
toit = poly(F, (0, 0), (832, 0), (832, 300), (700, 310), (690, 292), (600, 250), (520, 252), (300, 252), (230, 262), (150, 300), (100, 270), (0, 300))
trou = np.maximum(poly(F, (292, 200), (398, 140), (411, 145), (411, 240), (310, 240), (290, 222)), poly(F, (424, 145), (438, 140), (545, 205), (540, 236), (520, 240), (424, 240)))
sombre = lisse(l, 92, 66) * toit * (1 - trou)
sombre = np.maximum(sombre, poly(F, (396, 0), (434, 0), (434, 100), (396, 108)))
c.sauve('charpente', propre(base, sombre, 2), sombre, q=80)


def detoure(nom, clef, a0, a1):
    """Une image peinte sur un fond uni : distance a la couleur du fond, dont on retire le reflet."""
    v = lis(nom)
    fond = np.median(np.concatenate([v[:24].reshape(-1, 3), v[-24:].reshape(-1, 3)]), 0)
    n = fond / np.linalg.norm(fond)
    t = v / np.maximum(np.linalg.norm(v, axis=2, keepdims=True), 1)
    clair = lisse(v.max(2), 20, 70)
    a = 1 - lisse((t * n).sum(2), a0, a1) * clair
    a = lisse(flou(a, .7), .3, .8)
    return v, a


# ---- la feuille : plus sourde, l'ambre de la lampe garde sur le bas
v, a = detoure('greenhouse-feuille', None, .93, .975)
Y = grille(v.shape)[1]
rouge = lisse(v[..., 0] - v[..., 1], 6, 34) * lisse(v[..., 2], 60, 110)          # la lueur orange peinte sur le rose
a = a * (1 - rouge)
k, lab, st, _ = cv2.connectedComponentsWithStats((a > .3).astype(np.uint8))
a = a * np.isin(lab, [1 + i for i in range(k - 1) if st[1 + i, 4] > 900])
col = propre(v, a, 3)
col = col * np.array([.62, .74, .78]) + np.array([4, 8, 12])
c.sauve('feuille', col, a, scale=.5, q=86)

# ---- le pot pendu, sans la lueur peinte autour de l'ampoule (elle sera refaite, pour s'eteindre)
v, a = detoure('greenhouse-pot', None, .9, .96)
X, Y = grille(v.shape)
bulbe = disque(v.shape, 381, 838, 73)
pres = disque(v.shape, 381, 838, 150)
lueur = pres * (1 - bulbe) * (Y > 755)
petales = lisse(v.min(2), 150, 185) * lisse(v[..., 0], 190, 225)
tige = lisse(v[..., 1] - v[..., 2], 20, 50) * lisse(v.max(2), 190, 150)
trait = lisse(v.max(2), 95, 60)
a = np.where(lueur > .5, np.maximum(np.maximum(petales * lisse(v[..., 0] - v[..., 2], -30, 0), tige), trait), a)
a = np.maximum(a, bulbe)
a = lisse(flou(a, .7), .3, .75)
k, lab, st, _ = cv2.connectedComponentsWithStats((a > .3).astype(np.uint8))
a = a * np.isin(lab, [1 + i for i in range(k - 1) if st[1 + i, 4] > 60])
col = propre(v, a, 2)
col = col * (1 - bulbe[..., None]) * np.array([.66, .74, .72]) + col * bulbe[..., None]
c.sauve('pot', col, a, scale=.5, q=86)

# ---- les lierres
v, a = detoure('greenhouse-lierre', None, .93, .975)
X, Y = grille(v.shape)
col = propre(v, a, 2) * np.array([.7, .66, .72]) + np.array([4, 6, 8])
for nom, x0, x1 in (('lierre-a', 60, 220), ('lierre-b', 340, 500), ('lierre-c', 610, 770)):
    c.sauve(nom, col, a * (X >= x0) * (X < x1), scale=.3, q=84)
c.fini()
import sys
if len(sys.argv) > 1:
    r = []
    for n in ('charpente', 'feuille', 'pot', 'lierre-a'):
        i = Image.open(A + f'greenhouse-{n}.webp').convert('RGBA')
        i.thumbnail((620, 900))
        z = Image.new('RGBA', i.size, (150, 190, 175, 255)); z.alpha_composite(i); r.append(z)
    o = Image.new('RGB', (sum(i.width for i in r) + 30, max(i.height for i in r))); x = 0
    for i in r: o.paste(i.convert('RGB'), (x, 0)); x += i.width + 10
    o.save(sys.argv[1])
