# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Vaisseau : la cabine sans son hublot, la planete seule, deux nuages vus de haut, la fougere et son seau."""
from prep_outils import *

base = lis('deepSpace')
F = base.shape
xx, yy = grille(F)
c = Calques('deepSpace', 'deepSpace_boites.json')

# ---- le hublot : l'interieur du dernier trait noir
t = np.array([(400, 162), (440, 165), (480, 174), (520, 190), (560, 214), (590, 246), (612, 280), (626, 320), (634, 370), (637, 420), (638, 480), (638, 540), (636, 590), (628, 622), (610, 650), (580, 670), (540, 679),
              (440, 680.5), (300, 680), (252, 677), (215, 660), (188, 634), (172, 600), (166, 560), (164.5, 500), (165, 430), (169, 370), (178, 320), (193, 280), (216, 240), (248, 206), (290, 181), (340, 166)], np.float32)
k = np.linspace(0, 1, 12, endpoint=False)[:, None]            # un contour lisse passe par ces points
t = np.concatenate([.5 * (2 * b + (d - a) * k + (2 * a - 5 * b + 4 * d - e) * k ** 2 + (3 * b - a - 3 * d + e) * k ** 3)
                    for a, b, d, e in zip(np.roll(t, 1, 0), t, np.roll(t, -1, 0), np.roll(t, -2, 0))])
trou = lisse(flou(poly(F, *t), 1), .3, .7)
c.sauve('salle', base, 1 - trou, box=(0, 0, 832, 1248), q=84)

# ---- la planete : tout ce qui est sous l'arc, plus douce que la planche
CX, CY, R = 545, 1950, 1483
r = np.sqrt((xx - CX) ** 2 + (yy - CY) ** 2)
arc = R - r                                             # > 0 : sous l'horizon
p = base.copy()
l = p.max(2, keepdims=True)
p = p * (1 - .3 * lisse(l, 120, 235))                   # le trait blanc devient une lueur bleue
teinte = np.array([.86, 1.03, 1.02], np.float32)
p = np.clip(p * teinte + np.array([4, 12, 16]) * lisse(arc, -5, 60)[..., None], 0, 255)
dedans = dil(trou, 4)
terre = lisse(arc, -5, 2) * dedans
c.sauve('terre', p, terre, box=(158, 455, 644, 686), q=88)

# ---- les nuages : ceux de la plage, a plat et la nuit
n = lis('beach-cumulus')
Y = grille(n.shape)[1]
fond = np.median(n[:40].reshape(-1, 3), 0)
a = lisse(flou(lisse(np.abs(n - fond).max(2), 26, 95), .8), .25, .85)
g = propre(n, a, 4).mean(2, keepdims=True) / 255
nuit = np.array([58, 96, 122]) * (1 - g ** 2.2) + np.array([176, 200, 210]) * g ** 2.2
c.sauve('nuage-a', nuit, a * (Y < 565), scale=.34, q=84)
c.sauve('nuage-b', nuit, a * (Y >= 565), scale=.5, q=84)

# ---- la fougere, prise au tableau
tab = cale(lis('deepSpace-tableau'), base)
seau = coupe(tab, [(168, 808), (202, 802), (236, 808), (238, 826), (246, 832), (246, 856), (236, 878), (236, 910), (204, 918), (168, 912), (166, 880), (154, 852), (156, 834), (167, 832)], 4)
vert = lisse(flou(tab[..., 1] - .5 * (tab[..., 0] + tab[..., 2]), .8), 7, 20)
d = np.abs(tab - base).max(2)
zone = poly(F, (120, 740), (170, 700), (270, 700), (300, 760), (296, 800), (262, 806), (236, 816), (170, 816), (146, 800), (125, 760))
feuilles = lisse(flou(cv2.morphologyEx((((vert > .5) & (d > 12)) | ((poly(F, (172, 768), (236, 768), (240, 812), (172, 812)) > .5) & (d > 9))).astype(np.float32), cv2.MORPH_CLOSE, ell(2)) * zone, .9), .3, .75)
k, lab, st, _ = cv2.connectedComponentsWithStats((feuilles > .3).astype(np.uint8))
feuilles *= lab == 1 + np.argmax(st[1:, 4])
c.sauve('seau', propre(tab, seau, 3), seau)
c.sauve('fougere', propre(tab, feuilles, 2), feuilles, q=88)
c.fini()
import sys
if len(sys.argv) > 1:
    mg = np.array([255, 0, 255], np.float32)
    f = lambda col, al: col * al[..., None] + mg * (1 - al[..., None])
    o = np.hstack([f(base, 1 - trou)[140:700], f(p, terre)[140:700]])
    q = cv2.resize(np.hstack([f(tab, seau)[690:930, 110:310], f(tab, feuilles)[690:930, 110:310]]), None, fx=2, fy=2)
    z = np.zeros((560 + 480, 1664, 3), np.float32); z[:560] = o; z[560:, :800] = q
    Image.fromarray(np.clip(z, 0, 255).astype(np.uint8)).save(sys.argv[1])
