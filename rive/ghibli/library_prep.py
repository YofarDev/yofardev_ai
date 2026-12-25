# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Bibliotheque : la meme piece sous trois lumieres (lampe allumee, lampe eteinte, eclair), vitres decoupees, horloge
sans aiguilles ni balancier, paysage de nuit et bande de nuages d'orage. Ecrit rig/assets/library-*.webp et library_boites.json."""
from prep_outils import *

base = lis('library')
F = base.shape
xx, yy = grille(F)
c = Calques('library', 'library_boites.json')

# ---- les vitres, relevees a la main sur le trait des petits bois
COLS = [(305.6, 356.8), (362.6, 413.6), (418.5, 467.9), (474.1, 524.2)]
RANGS = [(233.6, 293.8), (300, 361.2), (370.2, 424.8), (431, 485.2), (492, 547.4), (553.3, 610.2), (616.6, 678.4)]
v = np.zeros(F[:2], np.float32)
for a, b in COLS:
    for h, d in RANGS:
        v = np.maximum(v, poly(F, (a, h), (b, h), (b, d), (a, d)))
haut = np.maximum(disque(F, 415.4, 205.7, 110.2, 109.8), poly(F, (305.4, 205), (525.4, 205), (525.4, 225.4), (305.4, 225.4))) * (yy < 225.4)
haut *= 1 - np.maximum(disque(F, 415.4, 213, 59, 59.4), poly(F, (356.4, 213), (474.4, 213), (474.4, 226), (356.4, 226)))
for q in ([(413.6, 90), (418.6, 90), (418.6, 160), (413.6, 160)], [(334.8, 138), (339.2, 134), (373.5, 172.5), (369, 177)], [(496.4, 138), (492, 134), (457.6, 172.5), (462, 177)]):
    haut *= 1 - poly(F, *q)
v = np.maximum(v, haut)
v = np.maximum(v, np.maximum(disque(F, 415.4, 213, 52.6), poly(F, (362.8, 213), (468, 213), (468, 225.4), (362.8, 225.4))) * (yy < 225.4))
z = lambda *p: [((x - 750) / 3 + 290, y / 3 + 390) for x, y in p]
for q in ([(411.5, 352.5), (424, 352.5), (424, 362), (411.5, 362)],                                             # le loquet, puis les livres
          z((740, 733), (787, 738), (791, 748), (838, 750), (843, 763), (919, 765), (923, 788), (955, 790), (986, 786), (1003, 845), (1012, 890), (740, 890)),
          z((1031, 828), (1075, 828), (1078, 872), (1275, 808), (1291, 838), (1288, 853), (1357, 853), (1359, 890), (1031, 890))):
    v *= 1 - poly(F, *q)
mur = 1 - lisse(flou(v, .8), .15, .85)

# ---- l'horloge : aiguilles et balancier s'en vont, ils bougent
CX, CY = 211.3, 425.8
aig = np.maximum(poly(F, (207, 397), (217, 397), (219, 432), (204, 432)), poly(F, (200, 401), (224, 401), (224, 413), (200, 413)))
def vitrine(im):
    """L'interieur de la caisse n'a qu'un fil vertical : on relie ligne a ligne ses deux bords propres."""
    out = im.copy()
    a, b = 181, 230
    g, d = [np.median(im[540:780, k - 1:k + 2], axis=(0, 1)) * 1.0 for k in (a, b)]
    t = ((xx - a) / (b - a))[..., None]
    m = lisse(flou(poly(F, (a, 531), (b, 531), (b, 784), (a, 784)), .8), .2, .8)[..., None]
    bois = (g * (1 - t) + d * t) * (1.1 - .25 * lisse(yy, 531, 784))[..., None]
    return out * (1 - m) + bois * m

lum = dict(lampe=base, nuit=cale(lis('library-nuit'), base), eclair=cale(lis('library-eclair'), base))
for nom, im in lum.items():
    im = vitrine(efface(im, aig, 5))
    c.sauve(nom, propre(im, mur, 3), mur, box=(0, 0, 832, 1248), q=86, scale=.6 if nom == 'eclair' else 1)
for nom, k in (('balancier', 'lampe'), ('balancier-nuit', 'nuit')):
    m = disque(F, 203.8, 668.2, 21.4)
    # le bout de tige peint sous le disque : on le recouvre avec le haut, en miroir
    im = lum[k].copy()
    bas = im[668:692].copy(); im[668:692] = np.where((np.abs(xx[668:692] - 206) < 5)[..., None], im[645:669][::-1], bas)
    c.sauve(nom, propre(im, m), m, scale=2)

# ---- dehors
deh = lis('library-dehors')
c.sauve('dehors', deh * np.array([.86, .92, .96], np.float32), box=(90, 330, 742, 1060), scale=.8)
n = lis('library-nuages')[18:814, 22:1194]
n = raccorde(cv2.resize(n, None, fx=.75, fy=.75, interpolation=cv2.INTER_AREA), 150)
gris = n.mean(2, keepdims=True)
n = (n * .55 + gris * .45) * np.array([.44, .54, .74], np.float32) + np.array([4, 8, 18], np.float32)
al = 1 - lisse(np.mgrid[:n.shape[0], :n.shape[1]][0].astype(np.float32), n.shape[0] * .52, n.shape[0] * .97) ** .8
c.sauve('nuages', n, al, box=(0, 0, n.shape[1], n.shape[0]), q=82)
c.fini()
