# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Cafe : la salle aux vitres decoupees, le chat, la rue remise sous la pluie (sans ciel), les nuages, la buee.
Ecrit rig/assets/cafe-*.webp et cafe_boites.json."""
from prep_outils import *

base = lis('cafe')
F = base.shape
xx, yy = grille(F)
c = Calques('cafe', 'cafe_boites.json')

# ---- les vitres
v = np.maximum(poly(F, (275, 332.5), (399.6, 332.5), (399.6, 748), (275, 748)), poly(F, (427.4, 332.5), (550.6, 332.5), (550.6, 748), (427.4, 748)))
haut = np.maximum(disque(F, 412, 280, 139, 131.5), poly(F, (273, 280), (551, 280), (551, 297), (273, 297))) * (yy < 297)
haut *= 1 - poly(F, (401, 120), (423.4, 120), (423.4, 300), (401, 300))
v = np.maximum(v, haut)
mur = 1 - lisse(flou(v, .8), .15, .85)
c.sauve('salle', propre(base, mur, 3), mur, box=(0, 0, 832, 1248))

# ---- le chat endormi sur la vitrine
chat = lis('cafe-chat')
a = coupe(chat, [(3, 490), (8, 470), (22, 455), (40, 446), (60, 446), (85, 455), (100, 457.5), (117, 458), (125, 449), (138, 465), (155, 467), (177, 470), (168, 487),
                 (169, 505), (160, 517), (145, 513), (130, 506), (121, 501), (105, 501), (100, 510), (88, 506), (82, 500), (72, 500), (70, 508), (50, 516), (25, 513), (10, 505)], 3)
c.sauve('chat', propre(chat, a, 3), a, scale=1.5)

# ---- la rue, retouchee en soir de pluie ; son ciel s'en va, les nuages passent derriere
r = lis('cafe-rue')
r = cv2.resize(r, (832, 1248), interpolation=cv2.INTER_AREA)
G = r.shape
X, Y = grille(G)
ciel = ((r[..., 2] > 175) & (r[..., 2] > r[..., 0] - 14) & (Y < 445) & (X > 130) & (X < 605)).astype(np.uint8)
n, lab = cv2.connectedComponents(cv2.morphologyEx(ciel, cv2.MORPH_OPEN, ell(1)))
ciel = np.isin(lab, [lab[y, x] for x, y in ((300, 60), (300, 200), (330, 370), (420, 330), (300, 20), (420, 420)) if lab[y, x]]).astype(np.uint8)
ciel = cv2.morphologyEx(ciel, cv2.MORPH_CLOSE, ell(4)).astype(np.float32)
mais = 1 - lisse(flou(dil(ciel, 1), 1), .3, .8)
lum = r.mean(2, keepdims=True)
chaud = lisse((r[..., 0] - r[..., 2]), 35, 110)[..., None] * lisse(lum, 120, 200)
blanc = lisse(lum[..., 0], 232, 246) * (flou(chaud[..., 0], 7) > .3)                          # le coeur blanc des lampes
chaud = np.maximum(chaud, flou(blanc.astype(np.float32), .8)[..., None])
nuit = (r * .45 + lum * .55) * np.array([.31, .43, .53], np.float32) + np.array([6, 14, 22], np.float32)
lueur = flou((r * chaud).astype(np.float32), 9)
out = nuit * (1 - chaud) + r * np.array([.98, .84, .62], np.float32) * chaud + lueur * np.array([.42, .30, .14], np.float32)
loin = (np.exp(-((X - 358) / 120) ** 2 - ((Y - 560) / 110) ** 2) * .5)[..., None]          # la brume au bout de la rue
out = out * (1 - loin) + np.array([74, 104, 126], np.float32) * loin
c.sauve('rue', propre(out, mais, 3), mais, box=(70, 0, 770, 1130), scale=.62, q=84)

# ---- les nuages de pluie
n = lis('library-nuages')[18:814, 22:1194]
n = raccorde(cv2.resize(n, None, fx=.42, fy=.42, interpolation=cv2.INTER_AREA), 84)
gris = n.mean(2, keepdims=True)
n = (n * .4 + gris * .6) * np.array([.42, .60, .74], np.float32) + np.array([6, 18, 30], np.float32)
c.sauve('nuages', n, box=(0, 0, n.shape[1], n.shape[0]), q=80)

# ---- la buee : un voile, plus dense en bas ; chaque morceau s'essuie
H = np.random.default_rng(4)
w, h = 150, 200
grain = flou(H.normal(size=(h, w)).astype(np.float32), 5); grain /= abs(grain).max()
px, py = grille((h, w))
b = lisse(1 - np.hypot((px - w / 2) / (w / 2), (py - h / 2) / (h / 2)), 0, .62) * (.86 + .3 * grain)
c.sauve('buee', np.full((h, w, 3), (186, 206, 214), np.float32), b * .8, box=(0, 0, w, h), scale=.5)
# ---- les gouttes restees sur la vitre
g = np.zeros((420, 300), np.float32)
for _ in range(150):
    x, y, k = H.uniform(3, 297), H.uniform(3, 417), H.uniform(.5, 1.5)
    g = np.maximum(g, disque(g.shape, x, y, k, k * H.uniform(1, 1.7)) * H.uniform(.2, .6))
for _ in range(22):
    x, y, L = H.uniform(5, 295), H.uniform(0, 330), H.uniform(20, 80)
    g = np.maximum(g, poly(g.shape, (x - .6, y), (x + .6, y), (x + 1.1, y + L), (x - 1.1, y + L)) * .4)
c.sauve('gouttes', np.full((420, 300, 3), (205, 226, 238), np.float32), g, box=(0, 0, 300, 420), aq=70)
c.fini()
