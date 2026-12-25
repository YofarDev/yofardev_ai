# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Plage : le premier plan sans son ciel, le ciel seul, deux cumulus entiers, la mouette posee et la mouette en vol
(corps, aile proche, aile lointaine). Ecrit rig/assets/beach-*.webp et beach_boites.json."""
from prep_outils import *

base = lis('beach')
F = base.shape
xx, yy = grille(F)
c = Calques('beach', 'beach_boites.json')

# ---- le ciel : tout ce qui a la couleur de sa ligne, au-dessus de l'horizon
ligne = np.median(base[:, 480:800], axis=1)[:, None]; ligne[688:] = ligne[687]; ligne = flou(ligne, 3)
terre = np.maximum(poly(F, (0, 560), (240, 560), (320, 596), (323, 646), (420, 664), (424, 684), (460, 688), (460, 700), (0, 700)), (yy > 693).astype(np.float32))
ciel = ((np.abs(base - ligne).max(2) < 30) & (terre < .5)).astype(np.uint8)
n, lab = cv2.connectedComponents(ciel)
tailles = np.bincount(lab.ravel()); tailles[0] = 0
ciel = np.isin(lab, np.where(tailles > 25)[0]).astype(np.uint8)
ciel = cv2.morphologyEx(ciel, cv2.MORPH_CLOSE, ell(1)).astype(np.float32)
sol = np.maximum(1 - lisse(flou(dil(ciel, 1), .8), .3, .85), yy > 692.5)
# Le poteau (et la mouette dessus) est au bord du tableau : on le ramene de D vers le centre, dans ce qu'un telephone montre.
D, X0 = 70, 668


def decale(im):
    """Fait glisser la bande de droite (le poteau, son ombre, ses herbes), raccordee au sable a gauche et a droite."""
    im = im.astype(np.float32)
    im[686:698, 600:] = im[686:698, 596:600].mean(1, keepdims=True)   # l'horizon, d'un seul trait
    s = im.copy()
    s[:, X0 - D:832 - D] = im[:, X0:]
    s[:, 804 - D:] = cv2.resize(im[:, 804:], (28 + D, im.shape[0]), interpolation=cv2.INTER_LINEAR)
    k = np.clip((np.arange(832) - (X0 - D)) / 30, 0, 1)
    k = k[None, :, None] if im.ndim == 3 else k[None]
    return s * k + im * (1 - k)


sol_col, sol = decale(propre(base, sol, 3)), decale(sol)
c.sauve('sol', sol_col, sol, box=(0, 330, 832, 1248), q=88)
c.sauve('ciel', np.repeat(ligne[:, :1], 32, 1), box=(0, 0, 32, 700), q=95)

# ---- les cumulus
n = lis('beach-cumulus')
G = n.shape
X, Y = grille(G)
fond = np.median(n[:40].reshape(-1, 3), 0)
a = lisse(np.abs(n - fond).max(2), 26, 95)
a = lisse(flou(a, .8), .25, .85)
gros = (Y < 565)
teinte = propre(n, a, 4) * np.array([1.0, 1.01, 1.03], np.float32)
c.sauve('nuage', teinte, a * gros, q=84, scale=.85)
c.sauve('nuage-petit', teinte, a * (1 - gros), q=84)

# ---- la mouette posee
m = lis('beach-nuages')
am = coupe(m, [(682.5, 743), (690, 740), (694, 735), (702, 733), (710, 737), (711, 751), (722, 755), (733, 765), (748, 783), (765, 789), (758, 793), (757, 797), (738, 793), (731, 792),
               (721, 795), (721, 811), (712, 814), (709, 812), (711, 806), (710, 794), (698, 787), (691, 775), (691, 757), (694, 748), (690, 746)], 3, bord=1.1)
am *= 1 - ((m[..., 2] > m[..., 0] + 22) & (yy > 792) & (xx < 730))                     # la mer entre les pattes
c.sauve('mouette', propre(m, am, 3), am, scale=2)

# ---- la mouette en vol
v = lis('beach-mouettes')[40:360, 45:385]
v = cv2.resize(v, None, fx=1.0, fy=1.0)
G = v.shape
rose = np.median(v[:20].reshape(-1, 3), 0)
_, lab = cv2.connectedComponents((np.abs(v - rose).max(2) < 30).astype(np.uint8))
av = lisse(flou((lab != lab[2, 170]).astype(np.float32), .7), .35, .8)
P = lambda *p: poly(G, *[(x - 45, y - 40) for x, y in p])
proche = P((178, 229.5), (188, 216), (197, 202), (205, 185), (217, 150), (230, 135), (290, 95), (372, 38), (384, 60), (384, 120), (300, 200), (262, 250), (249, 257.5), (238, 253), (222, 248), (200, 244), (188, 236))
loin = P((148.5, 223.8), (138, 190), (120, 168), (40, 110), (40, 38), (70, 38), (190, 170), (197, 202), (187.5, 219.5), (170, 219.3)) * (1 - proche)
c.sauve('vol-loin', propre(v, av * loin, 3), av * loin, scale=.62)
c.sauve('vol-proche', propre(v, av * proche, 3), av * proche, scale=.62)
corps = v.copy()
reste = av * (1 - lisse(flou(dil(proche, 1), .6), .3, .8)) * (1 - lisse(flou(loin, .5), .3, .8))
_, lab, st, _ = cv2.connectedComponentsWithStats((reste > .1).astype(np.uint8))
reste *= lab == 1 + np.argmax(st[1:, 4])
dos = P((186, 219.5), (205, 222), (228, 236), (250, 256.5), (252, 275), (180, 262), (170, 225))
corps = np.where(((dos > .5) & (proche > .02))[..., None] | ((dil(proche, 2) > .1) & (dos > .5))[..., None], np.array([250, 250, 250], np.float32), corps)
reste = np.maximum(reste, dos)
trait = np.zeros(G[:2], np.uint8)
t = np.linspace(0, 1, 30)[:, None]
p0, p1, p2, p3 = [np.array(p, np.float32) - (45, 40) for p in ((184, 220.2), (206, 221), (230, 238), (249, 257))]
b = (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3
cv2.polylines(trait, [np.round(b * 8).astype(np.int32)], False, 255, 3, cv2.LINE_AA, 3)
k = (trait / 255.)[..., None]
corps = corps * (1 - k) + 18 * k
reste = np.maximum(reste, k[..., 0])
c.sauve('vol-corps', propre(corps, reste, 3), reste, scale=.62)
c.fini()
import sys
if len(sys.argv) > 1:
    mg = np.array([255, 0, 255], np.float32)
    f = lambda col, al: col * al[..., None] + mg * (1 - al[..., None])
    im = np.hstack([f(corps, reste), f(v, av * proche), f(v, av * loin), f(m, am)[700:1020, 640:832]])
    d = np.zeros((832, im.shape[1], 3), np.float32); w = f(base, sol)[330:842]; d[:320] = im; d[320:832, :832] = w
    Image.fromarray(np.clip(d, 0, 255).astype(np.uint8)).save(sys.argv[1])
