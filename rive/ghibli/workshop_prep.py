# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Atelier : la grange sans l'ouverture de ses portes, la mer seule, l'hydravion sans son helice, accorde a la penombre."""
from prep_outils import *

vide = lis('workshop-vide')
F = vide.shape
xx, yy = grille(F)
c = Calques('workshop', 'workshop_boites.json')

porte = poly(F, (254, 427), (575, 427), (576.5, 798), (254, 798))
c.sauve('grange', vide, 1 - porte, box=(0, 0, 832, 1248), q=84)
# ---- dehors : la mer peinte ; le ciel est un degrade, les nuages passent entre les deux
mer = poly(F, (246, 645), (584, 645), (584, 804), (246, 804))
bas = vide.copy()
bas[640:810, 575:590] = bas[640:810, 562:577][:, ::-1]
bas[640:810, 244:256] = bas[640:810, 256:268][:, ::-1]
c.sauve('mer', bas, mer, box=(246, 640, 584, 804), q=86)
ile = lisse(flou(vide[..., 0] - vide[..., 2], .8), 38, 26) * poly(F, (530, 618), (574, 618), (574, 646), (530, 646))
c.sauve('ile', propre(vide, ile, 3), ile)

# ---- les nuages de la plage, a l'heure doree
n = lis('beach-cumulus')
Yn = grille(n.shape)[1]
fond = np.median(n[:40].reshape(-1, 3), 0)
an = lisse(flou(lisse(np.abs(n - fond).max(2), 26, 95), .8), .25, .85)
gris = propre(n, an, 4).mean(2, keepdims=True) / 255
dore = np.array([222, 178, 132]) * (1 - gris ** 2) + np.array([255, 246, 218]) * gris ** 2
c.sauve('nuage-a', dore, an * (Yn < 565), scale=.34, q=84)
c.sauve('nuage-b', dore, an * (Yn >= 565), scale=.45, q=84)

# ---- l'avion, sur fond vert
v = lis('workshop-avion')
G = v.shape
X, Y = grille(G)
exces = v[..., 1] - np.maximum(v[..., 0], v[..., 2])
a = lisse(flou(1 - lisse(exces, 25, 90), .7), .3, .8)
k, lab, st, _ = cv2.connectedComponentsWithStats((a > .3).astype(np.uint8))
a *= lab == 1 + np.argmax(st[1:, 4])
col = v.copy()
col[..., 1] = np.minimum(col[..., 1], np.maximum(col[..., 0], col[..., 2]) * 1.02)      # le vert qui bave
col = propre(col, a, 3)
# la penombre de la grange, et l'or de la mer qui remonte par-dessous
bas_ = lisse(Y, 330, 600)[..., None]
col = col * np.array([.62, .56, .58]) * (1 + .5 * bas_ * np.array([1.0, .82, .5]))
l = v.max(2, keepdims=True)
col += lisse(l, 190, 255) * np.array([26, 20, 8]) * (.4 + bas_)
c.sauve('avion', col, a, scale=.62, q=88)
c.fini()
