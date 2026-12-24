# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Decoupe ref/train.webp (decor valide) et ref/train-*.webp (paysage, rideaux) en calques rig/assets/train-*.webp, et ecrit train_boites.json.
Unites : celles du plan de travail (832 x 1248). Les bandes du paysage sont en pixels de leur dessin, 60_train.py les met a l'echelle."""
import json, os
import numpy as np, cv2
from PIL import Image
O = os.path.dirname(os.path.abspath(__file__)); A = O + '/rig/assets/'
def lis(n): return np.asarray(Image.open(f'{O}/ref/{n}.webp').convert('RGB')).astype(np.float32)
def ell(r): return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))
def dil(m, r): return cv2.dilate(m, ell(r))
def ero(m, r): return cv2.erode(m, ell(r))
def flou(m, s): return cv2.GaussianBlur(m, (0, 0), s)
def lisse(m, a, b): return np.clip((m - a) / (b - a), 0, 1)
boites = {}; tailles = {}
def poly(forme, *pts):
    m = np.zeros(forme[:2], np.uint8); cv2.fillPoly(m, [np.round(np.array(pts, np.float32) * 8).astype(np.int32)], 255, cv2.LINE_AA, 3)
    return m.astype(np.float32) / 255
def propre(col, a, r=5):
    """Etale la couleur du dedans sous le bord : pas de lisere du fond d'origine."""
    plein = (a > .97).astype(np.float32); k = plein[..., None]; som = flou(col * k, r); n = flou(plein, r)[..., None]
    return np.where((a > .97)[..., None], col, np.where(n > 1e-3, som / np.maximum(n, 1e-3), col))
def sauve(nom, col, a, box=None, q=88, scale=1):
    a = np.clip(a, 0, 1); H, W = a.shape
    if box is None:
        ys, xs = np.where(a > .02); box = (max(0, xs.min() - 2), max(0, ys.min() - 2), min(W, xs.max() + 3), min(H, ys.max() + 3))
    x0, y0, x1, y1 = map(int, box); boites[nom] = [x0, y0, x1, y1]; c = np.clip(col[y0:y1, x0:x1], 0, 255); al = a[y0:y1, x0:x1]
    im = Image.fromarray(c.astype(np.uint8)) if al.min() >= .999 else Image.fromarray(np.dstack([c, al * 255]).astype(np.uint8))
    if scale != 1: im = im.resize((max(1, round((x1 - x0) * scale)), max(1, round((y1 - y0) * scale))), Image.LANCZOS)
    f = A + f'train-{nom}.webp'; im.save(f, quality=q, method=6, alpha_quality=80); tailles[nom] = os.path.getsize(f)

def air(c, k, brume=(150, 186, 176)): return c * (1 - k) + np.array(brume, np.float32) * k      # le lointain palit, comme sur la peinture

# ---- le compartiment
src = lis('train'); H, W = src.shape[:2]; yy, xx = np.mgrid[:H, :W].astype(np.float32)
def coupe(pts, bande=4, trous=()):
    """Contour releve a la main, recale sur le trait par GrabCut dans une bande etroite."""
    p = poly(src.shape, *pts)
    for t in trous: p = p * (1 - poly(src.shape, *t))
    m = np.full((H, W), cv2.GC_BGD, np.uint8); m[dil(p, bande) > .5] = cv2.GC_PR_BGD; m[p > .5] = cv2.GC_PR_FGD; m[ero(p, bande) > .5] = cv2.GC_FGD
    x0, y0, x1, y1 = [int(v) for v in (min(a for a, _ in pts) - 40, min(b for _, b in pts) - 40, max(a for a, _ in pts) + 40, max(b for _, b in pts) + 40)]
    x0, y0, x1, y1 = max(0, x0), max(0, y0), min(W, x1), min(H, y1); c = np.ascontiguousarray(m[y0:y1, x0:x1])
    cv2.grabCut(np.ascontiguousarray(src[y0:y1, x0:x1, ::-1].astype(np.uint8)), c, None, np.zeros((1, 65)), np.zeros((1, 65)), 4, cv2.GC_INIT_WITH_MASK)
    o = np.zeros((H, W), np.float32); o[y0:y1, x0:x1] = np.isin(c, (cv2.GC_FGD, cv2.GC_PR_FGD))
    return lisse(flou(cv2.morphologyEx(o, cv2.MORPH_OPEN, ell(2)), 1.7), .22, .78)      # contour lisse, bord doux
RG = [(116,150),(122,146),(140,148),(150,143),(180,143),(195,145),(220,146),(224,152),(222,180),(222,260),(221,330),(219,390),(215,430),(211,470),(205,510),(199,540),(198,575),(201,600),(206,650),(211,690),(214,730),(212,738),(200,743),(185,742),(172,750),(155,747),(148,742),(135,741),(118,736),(117,725),(122,680),(128,630),(134,590),(137,565),(136,532),(132,505),(127,470),(123,420),(120,370),(118,300),(119,220),(119,185)]
RD = [(593,150),(596,147),(614,147),(620,142),(640,140),(655,143),(668,140),(680,143),(695,142),(701,148),(700,165),(698,180),(700,240),(701,300),(700,370),(698,430),(695,470),(690,500),(685,530),(684,555),(683,565),(685,600),(689,650),(692,700),(691,745),(675,752),(660,753),(645,747),(630,751),(612,749),(609,739),(594,738),(597,715),(603,680),(612,630),(619,590),(622,578),(621,545),(616,520),(610,490),(604,450),(601,410),(598,360),(597,300),(596,260),(597,200),(598,180)]
SAC = [(702,520),(715,511),(745,509),(757,501),(770,474),(800,476),(831,480),(831,655),(700,655),(694,640),(692,600),(694,560)]
TH = [(697,690),(706,680),(711,672),(732,672),(734,682),(742,690),(748,690),(744,708),(746,722),(750,760),(753,800),(754,830),(754,866),(700,866),(684,860),(680,850),(681,822),(668,790),(660,760),(661,735),(670,723),(690,720),(696,708)]
TR = [(688,729),(678,732),(671,742),(670,760),(676,785),(683,800),(686,770)]
OR = [(700,850),(704,835),(715,826),(728,824),(738,831),(748,823),(766,824),(776,831),(790,835),(799,848),(799,866),(790,878),(775,882),(758,878),(748,870),(735,872),(715,870),(704,863)]
sac, thermos, oranges = coupe(SAC), coupe(TH, 3, [TR]), coupe(OR, 3)
thermos = thermos * (1 - oranges)
rg = coupe(RG); rd = coupe(RD) * (1 - np.maximum(sac, thermos))
# fond sans rideaux ni thermos : ils bougent, rien ne doit rester derriere
caches = (dil(np.maximum.reduce([rg, rd, thermos]), 7) > .02) & (sac < .5) & (oranges < .5)
# la vitre
VX0, VY0, VX1, VY1, VR = 201, 187, 598, 704, 48
qx, qy = np.abs(xx - (VX0 + VX1) / 2) - (VX1 - VX0) / 2 + VR, np.abs(yy - (VY0 + VY1) / 2) - (VY1 - VY0) / 2 + VR
dist = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - VR
vitre = np.clip(.5 - dist, 0, 1)
# derriere les rideaux : le bois du mur, jamais le paysage ni le montant
fond = cv2.inpaint(src.astype(np.uint8), (caches | (dist < 26)).astype(np.uint8) * 255, 7, cv2.INPAINT_TELEA).astype(np.float32)
fond = np.where(((dist < 26) & ~caches)[..., None], src, fond)
# montants caches par les rideaux : refaits en suivant l'arrondi, a partir du profil du montant visible (bas de la fenetre)
prof = np.array([src[VY1 + d, 400:560].mean(0) for d in range(-2, 17)]); bande = (dist > -2) & (dist < 15) & caches
idx = np.clip(dist + 2, 0, 17); f0 = np.floor(idx).astype(int); fr = (idx - f0)[..., None]
doux = flou(bande.astype(np.float32), 1.2)[..., None]; fond = fond * (1 - doux) + (prof[f0] * (1 - fr) + prof[f0 + 1] * fr) * doux
sauve('interieur', fond, 1 - vitre, box=(0, 0, W, H), q=88)
sauve('rideau-g', propre(src, rg, 3), rg, q=88); sauve('rideau-d', propre(src, rd, 3), rd, q=88)
sauve('sac', src, sac * (xx < 730) * lisse(730 - xx, 0, 6), q=88); sauve('thermos', src, thermos, q=88); sauve('oranges', src, oranges, q=88)

# ---- le jour retire (rideaux fermes) : a multiplier. Les taches de soleil redescendent au ton du velours autour
R, G, B = src[..., 0], src[..., 1], src[..., 2]
banc = (yy > 736) & (yy < 1012) & (xx > 60)
soleil = flou((banc & (R > 172) & (R > G * 1.6) & (B > 48)).astype(np.float32), 2.2)
velours = np.array([133, 20, 52], np.float32)
veil = np.ones_like(src) * np.array([.80, .66, .56], np.float32)
veil = veil * (1 - soleil[..., None]) + np.minimum(1, velours / np.maximum(src, 1)) * np.array([1.0, .9, .85], np.float32) * soleil[..., None]
sauve('veil', flou(veil, 1.5) * 255, np.ones((H, W)), box=(0, 0, W, H), q=86, scale=.4)

for n, a in (('sac', sac * lisse(730 - xx, 0, 6)), ('thermos', thermos), ('oranges', oranges)):
    sauve(n + '-ombre', src * np.array([.80, .66, .56], np.float32), a, q=86)

# ---- rideaux tires : quatre dessins, le cote gauche seulement (le droit est son miroir)
K = 832 / 768; DX, DY = 60, 100      # ref/train-rideau-N.webp : fenetre (60,100,420,800) d'un dessin de 768 x 1152
def drape(n, *pts):
    """Le contour (en unites du dessin de 768) recale sur le trait, puis mis a l'echelle du plan de travail."""
    im = lis(f'train-rideau-{n}'); p = poly(im.shape, *[(x - DX, y - DY) for x, y in pts]); m = np.full(p.shape, cv2.GC_BGD, np.uint8)
    m[dil(p, 4) > .5] = cv2.GC_PR_BGD; m[p > .5] = cv2.GC_PR_FGD; m[ero(p, 4) > .5] = cv2.GC_FGD
    cv2.grabCut(np.ascontiguousarray(im[..., ::-1].astype(np.uint8)), m, None, np.zeros((1, 65)), np.zeros((1, 65)), 4, cv2.GC_INIT_WITH_MASK)
    a = cv2.morphologyEx(np.isin(m, (1, 3)).astype(np.uint8), cv2.MORPH_OPEN, ell(4)); _, lab, st, _ = cv2.connectedComponentsWithStats(a)
    a = lisse(flou((lab == 1 + st[1:, 4].argmax()).astype(np.float32), 1.7), .22, .78)
    a = np.where(yy[:a.shape[0], :a.shape[1]] < 32, np.minimum(a, p), a)      # pas les anneaux de la tringle
    a = a * dil(p, 2)
    sauve(f'rideau-{n}', propre(im, a, 3), a, q=86)
    if n == 4:      # le meme tissu sans soleil (tunnel) : le ton du haut du rideau partout, les plis gardes
        c = propre(im, a, 3); lum = c @ np.array([.3, .59, .11], np.float32); h = np.nonzero(a.max(1) > .9)[0][0]; b = np.zeros(a.shape, bool); b[h + 40:h + 62] = True; ton = np.median(c[(a > .9) & b], 0); l0 = float(ton @ np.array([.3, .59, .11]))
        f = lum / l0; f = np.where(f > 1, 1 + .10 * np.tanh(f - 1) * 2, f); sauve('rideau-5', np.clip(ton * f[..., None], 0, 255), a, q=86)
drape(1, (102,146),(112,137),(140,137),(165,134),(195,137),(222,139),(255,138),(284,137),(292,140),(288,165),(288,300),(287,480),(285,600),(284,738),(262,743),(240,741),(222,732),(200,726),(180,730),(165,738),(148,737),(142,724),(108,722),(106,600),(104,400),(102,250))
drape(2, (105,143),(130,140),(160,143),(200,142),(230,141),(262,142),(300,144),(320,141),(349,140),(346,170),(340,250),(328,340),(314,430),(302,520),(293,600),(277,680),(267,749),(240,741),(212,728),(218,710),(200,705),(188,709),(172,718),(160,712),(136,707),(105,705),(105,600),(105,400))
drape(3, (108,152),(130,150),(160,152),(195,152),(230,151),(265,153),(300,153),(335,150),(355,150),(384,155),(379,200),(374,240),(367,300),(361,340),(349,400),(338,445),(329,490),(318,530),(308,570),(299,600),(290,640),(284,665),(278,700),(268,742),(250,736),(224,712),(208,710),(190,716),(172,722),(160,716),(138,712),(108,710),(108,600),(108,400))
drape(4, (109,151),(130,149),(160,152),(195,149),(230,149),(262,151),(290,146),(320,149),(352,146),(384,149),(384,300),(384,500),(384,696),(372,700),(355,707),(338,698),(318,696),(300,707),(285,707),(268,696),(245,698),(232,707),(215,706),(200,697),(180,704),(166,708),(150,697),(138,703),(120,698),(109,696),(109,500),(109,300))

# ---- le paysage : bandes sur fond uni, detourees par ecart a la couleur du fond, releve ligne par ligne
def bande(nom, img, y0, y1, bg, seuil, x0=0, x1=None, scale=1, q=86, coul=lambda c: c, masque=None):
    im = lis(img); x1 = x1 or im.shape[1]; ec = np.sqrt(((flou(im, .7) - bg(im)) ** 2).sum(2)) if callable(bg) else bg
    a = lisse(ec, *seuil)
    a = cv2.morphologyEx(a, cv2.MORPH_CLOSE, ell(3)); a = cv2.morphologyEx(a, cv2.MORPH_OPEN, ell(1))
    if masque is not None: a = a * masque(im)
    sauve(nom, coul(propre(im, a, 4)), a, box=(x0, y0, x1, y1), q=q, scale=scale)
def lignes(*cols):  # couleur du fond par ligne, lue la ou il n'y a rien
    return lambda im: np.repeat(np.median(np.concatenate([im[:, a:b] for a, b in cols], 1), 1, keepdims=True), im.shape[1], 1)
def grille(im):     # yy, xx de cette image
    return np.mgrid[:im.shape[0], :im.shape[1]].astype(np.float32)
def chaud(c, r=1.02, b=.97): return c * np.array([r, 1, b], np.float32)
def teal(im):       # les nuages : ce qui n'est pas du ciel est bien plus rouge que lui
    return flou(im, .6)[..., 0]
im = lis('train-nuages')
def nua(im): return lisse(teal(im), 62, 118)
def bout(a, r):     # un nuage que le bord de l'image coupe droit finit en boule : sinon la coupure passe dans la fenetre a chaque tour
    y, x = np.mgrid[:a.shape[0], :r].astype(np.float32); ys = np.where(a[:, r] > .5)[0]
    for g in np.split(ys, np.where(np.diff(ys) > 1)[0] + 1):
        c, h = (g[0] + g[-1]) / 2, (g[-1] - g[0]) / 2 + 1; d = np.sqrt(((r - x) / (r - 2)) ** 2 + ((y - c) / h) ** 2)
        z = slice(max(0, g[0] - 60), g[-1] + 60); a[z, :r] = np.minimum(a[z, :r], lisse(1 - d[z], 0, .06))
    return a
a = nua(im); a = cv2.morphologyEx(a, cv2.MORPH_OPEN, ell(2)); a = bout(a, 34); a = bout(a[:, ::-1].copy(), 34)[:, ::-1]; sauve('nuages', propre(im, a, 4), a, box=(0, 130, 1536, 480), q=86, scale=.62)
# cote : les collines seulement, la mer est un degrade dans 60_train.py
bande('cote', 'train-cote', 392, 448, lignes((690, 745), (800, 840), (1420, 1530)), (16, 30), q=88, masque=lambda im: (grille(im)[0] < 446.5) * (np.abs(grille(im)[1] - 772) > 30) * 1.)
bande('voilier', 'train-cote', 424, 484, lignes((700, 745), (800, 840)), (34, 60), 744, 802, q=84)
# viaduc : la pierre est grise, le ciel et la mer sont bleus
im = lis('train-viaduc'); d = flou(np.maximum(im[..., 1], im[..., 2]) - im[..., 0], .6); g = grille(im)
a = (1 - lisse(d, 26, 44)) * (g[0] > 351) * (g[0] < 523); a = cv2.morphologyEx(a.astype(np.float32), cv2.MORPH_CLOSE, ell(1)); a = cv2.morphologyEx(a, cv2.MORPH_OPEN, ell(2))
sauve('viaduc', air(propre(im, a, 3), .30, (196, 206, 192)), a, box=(0, 348, 1536, 526), q=86)
bande('ilot', 'train-ilot', 104, 464, lambda im: np.repeat(np.median(im[:, :90], 1, keepdims=True), im.shape[1], 1), (26, 44), 94, 912, scale=.75, q=86, coul=lambda c: air(c, .24, (120, 182, 150)))
# rive : sans le cadre de fenetre peint autour ; l'herbe descend jusqu'au bas de la bande
im = lis('train-rive'); g = grille(im); x0, x1 = 68, 1440; ciel = lignes((700, 1300))(im); ciel[400:] = ciel[395]
a = lisse(np.sqrt(((flou(im, .7) - ciel) ** 2).sum(2)), 26, 46); a[:270] = 0; a[590:] = 1
a = cv2.morphologyEx(a, cv2.MORPH_CLOSE, ell(4)); n, lab = cv2.connectedComponents((a > .4).astype(np.uint8)); a = a * dil((lab == lab[600, 700]).astype(np.float32), 2)
bas = (g[0] > 603) | ((g[1] < 110) & (g[0] > 520 + (g[1] - 48) * 1.35)) | ((g[1] > 1380) & (g[0] > 603 - (g[1] - 1380) * 1.3))
im = np.where(bas[..., None], cv2.inpaint(im.astype(np.uint8), bas.astype(np.uint8) * 255, 5, cv2.INPAINT_TELEA), im)
sauve('rive', air(propre(im, a, 4), .20, (104, 176, 120)), a, box=(x0, 276, x1, 616), q=86, scale=.85)
# entree du tunnel : le talus puis le mur, assombri vers l'interieur
im = lis('train-portail'); g = grille(im); b = np.repeat(np.median(im[:, 330:520], 1, keepdims=True), im.shape[1], 1); b[540:] = b[520]
a = lisse(np.sqrt(((flou(im, .7) - b) ** 2).sum(2)), 24, 42); a = np.where((g[0] > 540) & (g[1] < 560), 1 - ((np.abs(im[..., 2] - im[..., 1]) < 22) & (im[..., 1] - im[..., 0] > 48)), a); a = np.maximum(a, (g[1] > 566) * 1.); a = cv2.morphologyEx(a.astype(np.float32), cv2.MORPH_OPEN, ell(3)); a = cv2.morphologyEx(a, cv2.MORPH_CLOSE, ell(3))
n, lab = cv2.connectedComponents((a > .4).astype(np.uint8)); a = a * dil((lab == lab[700, 900]).astype(np.float32), 2)
rond = np.minimum((g[1] - 190) ** 2 + (g[0] - 690) ** 2 < 112 ** 2, 1) | (g[1] > 190); a = a * flou(rond.astype(np.float32), .8)      # le buisson de gauche etait coupe droit par le bord de l'image
om = lisse(g[1], 640, 880)[..., None] ** 1.2; im = propre(im, a, 4) * (1 - om) + np.array([20, 17, 24], np.float32) * om
sauve('portail', im, a, box=(0, 0, 892, 832), q=86, scale=.62)
json.dump(boites, open(O + '/train_boites.json', 'w'), indent=0)
print({k: v for k, v in tailles.items()}, sum(tailles.values()))

# ---- planche de controle
T = [Image.open(A + f'train-{n}.webp').convert('RGBA') for n in tailles if n != 'veil']
P = Image.new('RGBA', (2300, 2600), (200, 40, 200, 255)); x = y = h = 0
for t in T:
    if x + t.width > 2300: x, y, h = 0, y + h + 6, 0
    P.alpha_composite(t, (x, y)); x += t.width + 6; h = max(h, t.height)
os.makedirs(O + '/rig/build', exist_ok=True); P.convert('RGB').save(O + '/rig/build/train_controle.png')
