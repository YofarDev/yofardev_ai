# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Foret : le decor sans ses touffes de feuilles, trois touffes et une fougere qui bougent au vent, les rayons, les
taches de soleil au sol, l'ecureuil (assis, sa queue, deux foulees). Ecrit rig/assets/forestCabin-*.webp."""
from prep_outils import *

base = lis('forestCabin')
F = base.shape
xx, yy = grille(F)
lum = base @ np.array([.3, .59, .11], np.float32)
c = Calques('forestCabin', 'forestCabin_boites.json')


def touffe(pts, sombre, protege=None):
    """GrabCut : le sombre du polygone est feuille a coup sur, le dehors est fond, le reste se decide a la couleur."""
    p = poly(F, *pts)
    if protege is not None:
        p *= 1 - protege
    m = np.where(p > .5, cv2.GC_PR_BGD, cv2.GC_BGD).astype(np.uint8)
    m[(p > .5) & (lum < sombre + 22)] = cv2.GC_PR_FGD
    m[(p > .5) & (lum < sombre)] = cv2.GC_FGD
    x0, y0 = [max(0, min(q[i] for q in pts) - 30) for i in (0, 1)]
    x1, y1 = [max(q[i] for q in pts) + 30 for i in (0, 1)]
    s = np.ascontiguousarray(m[y0:y1, x0:x1])
    cv2.grabCut(np.ascontiguousarray(base[y0:y1, x0:x1, ::-1].astype(np.uint8)), s, None, np.zeros((1, 65)), np.zeros((1, 65)), 3, cv2.GC_INIT_WITH_MASK)
    o = np.zeros(F[:2], np.float32); o[y0:y1, x0:x1] = np.isin(s, (1, 3))
    n, lab, st, _ = cv2.connectedComponentsWithStats((o > .5).astype(np.uint8))
    for i in range(1, n):
        if st[i, 4] < 120:
            o[lab == i] = 0
    return lisse(flou(cv2.morphologyEx(o, cv2.MORPH_CLOSE, ell(2)), 1.1), .25, .8)


branche = poly(F, (376, 116), (392, 130), (430, 166), (484, 166), (440, 90), (436, 60), (476, 60), (510, 126), (545, 168), (600, 205), (600, 300), (500, 212), (480, 196), (425, 188), (382, 146))
tronc = np.maximum(branche, poly(F, (636, 20), (832, 0), (832, 460), (680, 460), (660, 230)))
A = touffe([(66, 0), (470, 0), (470, 60), (440, 62), (452, 100), (470, 168), (430, 166), (376, 120), (366, 150), (342, 172), (322, 206), (225, 212), (228, 170), (140, 190), (134, 150), (70, 100), (70, 40)], 62, branche)
B = touffe([(340, 160), (376, 142), (422, 188), (480, 194), (512, 226), (506, 262), (482, 300), (428, 290), (424, 324), (404, 336), (330, 344), (300, 300), (260, 284), (262, 250), (240, 230), (258, 196), (320, 206)], 66, branche)
C_ = touffe([(545, 60), (600, 50), (640, 60), (652, 90), (662, 180), (628, 202), (600, 180), (570, 160), (540, 170), (530, 140), (560, 118)], 78, tronc)
f = poly(F, (212, 960), (205, 880), (214, 850), (224, 815), (240, 820), (250, 860), (285, 838), (294, 842), (280, 870), (310, 880), (300, 893), (268, 905), (305, 940), (300, 950), (324, 960), (280, 968))
clair = lisse(flou(base[..., 1] - 1.05 * base[..., 2] + .25 * base[..., 0], .8), 38, 62)
D = f * np.maximum(clair, 0) * (yy < 925)

ouvre = np.maximum.reduce([A, B, C_, D])
A *= 1 - lisse(xx, 425, 468) * (yy < 110)                  # les coupes droites se fondent
C_ *= lisse(yy, 58, 92)
trou = dil((ouvre > .08).astype(np.float32), 3) * (1 - branche)
sol = efface(base, trou, 5)
coeur = flou(ero((ouvre > .5).astype(np.float32), 9), 3)[..., None]           # le coeur des touffes reste sombre dessous
sol = sol * (1 - coeur) + flou(base, 2.5) * coeur
sol = np.where((branche > .5)[..., None], base, sol)
c.sauve('sol', sol, q=84)
for n, a in (('touffe-a', A), ('touffe-b', B), ('touffe-c', C_), ('fougere', D)):
    c.sauve(n, propre(base, a, 3), a, q=82)
c.sauve('branche', base, lisse(flou(branche, 1), .3, .8), q=84)
# ---- les rayons : trois lames de lumiere en biais, douces
u = (xx + .69 * yy)                                     # constant le long d'un rayon
for nom, lames in (('rayon-a', ((600, 34, 1), (770, 22, .7))), ('rayon-b', ((480, 40, .8), (690, 26, 1), (900, 30, .6)))):
    a = sum(k * np.exp(-((u - m) / w) ** 2) for m, w, k in lames)
    a = a * lisse(yy, 60, 340) * (1 - lisse(yy, 520, 1000)) * .5
    c.sauve(nom, np.ones(F, np.float32) * np.array([244, 246, 172]), a, box=(0, 0, 832, 1000), scale=.2, aq=90)
# ---- les taches de soleil au sol
t = lisse(flou(lum, 1.2), 158, 205) * lisse(yy, 905, 960) * (1 - poly(F, (0, 1248), (0, 800), (230, 940), (100, 1010), (140, 1100), (230, 1248)))
t *= 1 - poly(F, (590, 940), (832, 900), (832, 1248), (600, 1248))
c.sauve('taches', np.ones(F, np.float32) * np.array([255, 246, 190]), t * .8, scale=.4, aq=85)

# ---- l'ecureuil, retourne vers la gauche ; les planches sont a grande taille
s = lis('forestCabin-ecureuil')
bleu = np.median(s[:30].reshape(-1, 3), 0)
_, lab, st, _ = cv2.connectedComponentsWithStats((np.abs(s - bleu).max(2) < 34).astype(np.uint8))
ae = lisse(flou(1 - ((lab > 0) & (st[lab, 4] > 25)).astype(np.float32), .8), .3, .8)
G = s.shape
# le roux de la planche est plus orange que celui du tableau
roux = np.clip(s * np.array([.98, .80, .78]) + np.array([4, 0, 0]), 0, 255)
s = np.where((s[..., 0] > s[..., 2] + 60)[..., None], roux, s)
corps = poly(G, (153, 262), (160, 248), (175, 232), (205, 214), (218, 200), (212, 110), (310, 110), (310, 332), (160, 332), (146, 300), (147, 280))
queue = poly(G, (40, 80), (190, 80), (190, 226), (176, 238), (168, 262), (168, 320), (40, 320))
quoi = {'assis': (s, ae * corps, .38), 'queue': (s, ae * queue * (1 - corps * 0) * (1 - poly(G, (190, 225), (205, 214), (240, 190), (240, 332), (175, 332), (175, 240))), .38),
        'saut': (s, ae * poly(G, (770, 100), (1120, 100), (1120, 360), (770, 360)), .38), 'course': (s, ae * poly(G, (50, 480), (310, 480), (310, 745), (50, 745)), .38)}
for n, (col, a, e) in quoi.items():
    c.sauve(n, propre(col, a, 3), a, scale=e, q=88)
c.fini()
import sys
if len(sys.argv) > 1:
    mg = np.array([255, 0, 255], np.float32)
    g = lambda col, al: col * al[..., None] + mg * (1 - al[..., None])
    im = np.hstack([sol[:620], g(base, ouvre)[:620]])
    e = np.hstack([g(s, quoi['assis'][1])[80:340, 40:320], g(s, quoi['queue'][1])[80:340, 40:320], g(s, quoi['saut'][1])[80:340, 760:1120], g(s, quoi['course'][1])[480:740, 40:320]])
    o = np.zeros((880, 1664, 3), np.float32); o[:620] = im; o[620:, :e.shape[1]] = e
    Image.fromarray(np.clip(o, 0, 255).astype(np.uint8)).save(sys.argv[1])
