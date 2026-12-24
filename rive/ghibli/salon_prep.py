# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Decoupe ref/salon-large.webp en calques rig/assets/salon-*.webp et ecrit salon_boites.json.
Unites : pixels du dessin valide, pose en (OX, OY) dans l'image large. 50_salon.py met le tout a l'echelle."""
import json, os
import numpy as np, cv2
from PIL import Image
O = os.path.dirname(os.path.abspath(__file__)); A = O + '/rig/assets/'
src = np.asarray(Image.open(O + '/ref/salon-large.webp').convert('RGB')).astype(np.float32)
OX, OY = 126, 214
H, W = src.shape[:2]; yy, xx = np.mgrid[:H, :W]; yy -= OY; xx -= OX
rgb8 = src.astype(np.uint8); R, G, B = src[..., 0], src[..., 1], src[..., 2]; L = .3 * R + .59 * G + .11 * B
def poly(*pts, o=(0, 0), k=1):
    m = np.zeros((H, W), np.uint8)
    cv2.fillPoly(m, [np.round(np.array([[OX + o[0] + x / k, OY + o[1] + y / k] for x, y in pts]) * 4).astype(np.int32)], 255, cv2.LINE_AA, 2)
    return m.astype(np.float32) / 255
def dil(m, r): return cv2.dilate(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1)))
def ero(m, r): return cv2.erode(m, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1)))
def flou(m, s): return cv2.GaussianBlur(m, (0, 0), s)
boites = {}
def sauve(nom, col, alpha, box=None, q=80, scale=1):
    a = np.clip(alpha, 0, 1)
    if box is None:
        ys, xs = np.where(a > .02); box = (max(0, xs.min() - 2), max(0, ys.min() - 2), min(W, xs.max() + 3), min(H, ys.max() + 3))
    else: box = (box[0] + OX, box[1] + OY, box[2] + OX, box[3] + OY)
    x0, y0, x1, y1 = [int(v) for v in box]; boites[nom] = [x0 - OX, y0 - OY, x1 - OX, y1 - OY]
    c = np.clip(col[y0:y1, x0:x1], 0, 255); al = a[y0:y1, x0:x1]
    if col.shape[:2] == al.shape and al.min() >= .999: im = Image.fromarray(c.astype(np.uint8))
    else: im = Image.fromarray(np.dstack([c, al * 255]).astype(np.uint8))
    if scale != 1: im = im.resize((max(1, round((x1 - x0) * scale)), max(1, round((y1 - y0) * scale))), Image.LANCZOS)
    f = A + f'salon-{nom}.webp'; im.save(f, quality=q, method=6, alpha_quality=80)
    return os.path.getsize(f)

# ---- fenetre : ouverture centrale et vitres (releve sur un agrandissement x3 depuis 250,150)
F = dict(o=(250, 150), k=3)
ouverture = poly((192, 170), (778, 170), (778, 1575), (192, 1575), **F)
vitres = [poly((a, b), (c, d), (c, e), (a, f), **F) for a, b, c, d, e, f in (
    (62, 128, 100, 150, 405, 392), (116, 172, 150, 190, 448, 436), (60, 440, 100, 458, 712, 702), (116, 476, 148, 492, 752, 742),
    (60, 734, 100, 748, 1042, 1036), (116, 764, 148, 774, 1062, 1058), (60, 1074, 100, 1080, 1522, 1526), (116, 1090, 148, 1094, 1512, 1516),
    (826, 186, 900, 138, 390, 434), (826, 478, 902, 446, 700, 726), (826, 768, 902, 750, 1036, 1052), (826, 1092, 902, 1086, 1526, 1508))]
vitre = np.maximum.reduce(vitres)
fen = np.maximum(ouverture, vitre)
# le ciel : ce qui est bleu et assez clair au-dessus des toits
ciel = (fen > .5) & ((yy < 545) | ((L > 82) & (yy < 605) & (B > R + 6)))
ciel = ciel.astype(np.uint8)
n_, lab = cv2.connectedComponents(ciel, connectivity=4)
haut = set(np.unique(lab[(yy < 540) & (ciel > 0)])) - {0}
ciel = np.isin(lab, list(haut)).astype(np.float32)
trou = np.clip(flou(ciel, .6), 0, 1)
# degrade du ciel, releve dans les trouees
cles = [(150, (14, 52, 92)), (215, (15, 58, 100)), (290, (18, 68, 108)), (370, (24, 80, 120)), (440, (32, 95, 132)), (500, (58, 112, 143)), (540, (88, 128, 150)), (575, (112, 136, 155)), (640, (100, 122, 148))]
grad = np.stack([np.interp(np.arange(H) - OY, [c[0] for c in cles], [c[1][i] for c in cles]) for i in range(3)], 1)
fond = np.repeat(grad[:, None, :], W, 1).astype(np.float32)
taille = dict()
taille['ciel'] = sauve('ciel', fond, np.ones((H, W)), box=(250, 150, 580, 620), q=80, scale=.25)

# nuages : ecart au degrade
ecart = np.sqrt(((flou(src, .8) - fond) ** 2).sum(2))
nu = np.clip((ecart - 12) / 14, 0, 1) * ero((ouverture > .5).astype(np.float32), 2) * ciel * (yy > 230) * (yy < 549)
nu = cv2.morphologyEx((nu * 255).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)).astype(np.float32) / 255
F3 = dict(o=(250, 150), k=3)
# gros nuage : sa silhouette relevee a la main, prolongee en boules la ou un montant le coupait
g_forme = poly((192,640),(215,608),(268,622),(285,590),(258,520),(288,478),(348,466),(362,418),(418,428),(412,362),(468,315),(560,295),(622,345),(645,388),(702,378),(760,398),(790,420),(825,455),(832,505),(812,555),(850,600),(856,660),(828,700),(866,748),(848,820),(795,850),(745,892),(650,898),(575,872),(500,880),(400,862),(345,845),(262,838),(215,815),(165,800),(178,745),(148,705),(172,665), **F3)
def bruit(g):   # sur le cadre d'origine, pour garder la meme silhouette
    b = cv2.GaussianBlur(np.random.RandomState(g).normal(0, 1, (1248, 832)).astype(np.float32), (0, 0), 6)
    return cv2.copyMakeBorder(b, OY, H - 1248 - OY, OX, W - 832 - OX, cv2.BORDER_REPLICATE)
nx = (10 * bruit(3) * 6).astype(np.float32)
ny = (10 * bruit(4) * 6).astype(np.float32)
g_forme = np.clip((flou(g_forme, 4) - .5) * 5 + .5, 0, 1)
g_forme = cv2.remap(g_forme, (xx + OX + nx).astype(np.float32), (yy + OY + ny).astype(np.float32), cv2.INTER_LINEAR)
dedans = ero((ouverture > .5).astype(np.float32), 2)
g_col = cv2.inpaint(rgb8, ((g_forme > 0) & (dedans < .5)).astype(np.uint8) * 255, 9, cv2.INPAINT_NS).astype(np.float32)
g_col = np.where((dedans < .5)[..., None], flou(g_col, 3), src)
gros = flou(g_forme, .6) * np.where(dedans > .5, np.clip((ecart - 7) / 10, 0, 1) if False else 1, 1)
gros = gros * np.where((dedans > .5) & (ecart < 9), np.clip(ecart / 9, 0, 1) ** 2, 1)
def bande(y0, y1):   # bandes basses : les bouts coupes par les montants s'amincissent en pointe
    a = nu * np.clip((yy - y0) / 3, 0, 1) * np.clip((y1 - yy) / 3, 0, 1)
    n_, lab = cv2.connectedComponents((a > .3).astype(np.uint8))
    out = a.copy()
    for i in range(1, n_):
        z = lab == i; ys, xs = np.where(z); mid = (ys.min() + ys.max()) / 2 - OY; h = (ys.max() - ys.min()) / 2 + 1
        for touche, d in ((xs.min() - OX < 320, xx - 315.0), (xs.max() - OX > 503, 508.0 - xx)):
            if touche:
                lim = h * np.sqrt(np.clip(d / 34, 0, 1))
                out = np.where(z, out * np.clip(lim - np.abs(yy - mid) + .5, 0, 1), out)
    return out
col = src.copy()
P = 420   # periode des deux bandes (elles sont dessinees deux fois cote a cote)
def pose(dst_c, dst_a, c, a, dx, dy=0, miroir=False, cx=412 + OX):
    if miroir:
        c = cv2.flip(c, 1); a = cv2.flip(a, 1); dx -= W - 2 * cx
    M = np.float32([[1, 0, dx], [0, 1, dy]])
    c2 = cv2.warpAffine(c, M, (dst_a.shape[1], H)); a2 = cv2.warpAffine(a, M, (dst_a.shape[1], H))
    m = (a2 > dst_a)[..., None]; dst_c[:] = np.where(m, c2, dst_c); dst_a[:] = np.maximum(dst_a, a2)
def couche(nom, morceaux):
    wl = 1400; c = np.zeros((H, wl, 3), np.float32); a = np.zeros((H, wl), np.float32)
    for y0, y1, dx, dy, mir in morceaux:
        if y1 is None and y0 == 1:
            M2 = np.float32([[.7, 0, (412 + OX) * .3], [0, .7, (420 + OY) * .3]])
            pose(c, a, cv2.warpAffine(g_col, M2, (W, H)), cv2.warpAffine(gros, M2, (W, H)), dx + 200, dy, mir)
        elif y1 is None: pose(c, a, g_col, gros, dx + 200, dy, mir)
        else: pose(c, a, col, bande(y0, y1), dx + 200, dy, mir)
    c = np.where(a[..., None] > .03, c, np.array([50, 80, 115], np.float32))
    ys, xs = np.where(a > .02); x0, x1, y0, y1 = xs.min() - 2, xs.max() + 3, ys.min() - 2, ys.max() + 3
    Image.fromarray(np.dstack([c, a * 255]).astype(np.uint8)[y0:y1, x0:x1]).save(A + f'salon-{nom}.webp', quality=78, method=6, alpha_quality=70)
    boites[nom] = [int(x0 - 200 - OX), int(y0 - OY), int(x1 - 200 - OX), int(y1 - OY)]
    return os.path.getsize(A + f'salon-{nom}.webp')
# gros nuage : sa place d'origine, puis une seule copie plus petite de l'autre cote de la periode
taille['nuage-gros'] = couche('nuage-gros', [(0, None, 0, 0, False), (1, None, 250, 0, True)])
taille['nuage-bas'] = couche('nuage-bas', [(450, 566, 0, 0, False), (450, 500, 215, 24, False), (500, 549, 195, -12, True)])

# ---- chat (releve sur un agrandissement x6 depuis 610,620)
C = dict(o=(610, 620), k=6)
zone = poly((180, 360), (260, 370), (290, 420), (370, 395), (450, 335), (480, 420), (560, 410), (660, 375), (820, 380), (960, 440), (1060, 540), (1100, 620), (1150, 680), (1140, 750), (1060, 790), (900, 805), (700, 800), (580, 780), (540, 735), (440, 735), (300, 735), (170, 700), (170, 620), (215, 590), (195, 500), (185, 420), **C)
orange = (((R - B) > 38) & (R > 95) & (zone > .5)).astype(np.uint8)
# GrabCut : le roux est sur, le trait sombre est retrouve sur son contour
gc = np.where(dil(zone, 3) > .5, cv2.GC_PR_BGD, cv2.GC_BGD).astype(np.uint8)
gc[zone > .5] = cv2.GC_PR_FGD
gc[ero(orange.astype(np.float32), 1) > .5] = cv2.GC_FGD
x0_, y0_, x1_, y1_ = 618 + OX, 660 + OY, 820 + OX, 772 + OY
big = cv2.resize(rgb8[y0_:y1_, x0_:x1_], None, fx=4, fy=4, interpolation=cv2.INTER_CUBIC)
gcb = cv2.resize(gc[y0_:y1_, x0_:x1_], None, fx=4, fy=4, interpolation=cv2.INTER_NEAREST)
cv2.setRNGSeed(1)
cv2.grabCut(big, gcb, None, np.zeros((1, 65)), np.zeros((1, 65)), 6, cv2.GC_INIT_WITH_MASK)
m = np.isin(gcb, (cv2.GC_FGD, cv2.GC_PR_FGD)).astype(np.uint8)
n_, lab, st, _ = cv2.connectedComponentsWithStats(m); m = (lab == 1 + st[1:, 4].argmax()).astype(np.uint8)
m = cv2.morphologyEx(m, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
cs, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE); m = np.zeros_like(m); cv2.drawContours(m, cs, -1, 1, -1)
chat = np.zeros((H, W), np.float32)
chat[y0_:y1_, x0_:x1_] = cv2.resize(m.astype(np.float32), (x1_ - x0_, y1_ - y0_), interpolation=cv2.INTER_AREA)
chat = np.clip(flou(dil((chat > .4).astype(np.float32), 1), .6), 0, 1)

p_tete = poly((180, 355), (262, 368), (292, 425), (368, 405), (452, 330), (484, 440), (500, 530), (478, 578), (420, 625), (340, 655), (270, 640), (215, 592), (196, 510), **C)
p_oreille = poly((368, 405), (452, 332), (478, 440), (468, 462), (420, 436), **C)
p_queue = poly((562, 700), (620, 678), (720, 688), (860, 705), (1000, 690), (1070, 640), (1100, 625), (1150, 690), (1140, 750), (1060, 792), (900, 808), (700, 802), (590, 782), (550, 740), **C)
tete = chat * p_tete
oreille = tete * p_oreille
tete_s = tete * (1 - ero(p_oreille, 2))
queue = chat * p_queue * (1 - p_tete)
# corps : le chat sans tete ni queue, et de la fourrure repeinte sous la tete et la queue
dessous = poly((300, 560), (400, 500), (470, 400), (560, 420), (600, 600), (640, 690), (900, 660), (1085, 640), (1120, 700), (1060, 745), (600, 745), (420, 700), (300, 690), (238, 655), (232, 590), **C)
dessous = np.maximum(dessous, ((ero(chat, 2) > .5) & (xx > 722) & (yy > 700) & (yy < 744)).astype(np.float32))
garde = (chat > .5) & (dil(p_tete, 2) < .5) & (dil(p_queue, 2) < .5)
fourrure_src = rgb8.copy()
trou_c = ((dil(dessous, 3) > .5) & ~garde).astype(np.uint8)
sombre = (L < 80)
fourrure = cv2.inpaint(fourrure_src, ((trou_c > 0) | ((dil((~garde).astype(np.float32), 1) > .5) & sombre & (dessous > .5))).astype(np.uint8), 6, cv2.INPAINT_NS).astype(np.float32)
moy = np.median(src[garde & (L > 110)], 0)
fourrure = np.where(trou_c[..., None] > 0, fourrure * .35 + moy * .65, fourrure)
fourrure = np.where(trou_c[..., None] > 0, flou(fourrure, 2.5), src)
corps = np.maximum(chat * (1 - p_tete) * (1 - p_queue), np.clip(flou(dessous, .8), 0, 1))
n_, lab, st, _ = cv2.connectedComponentsWithStats((corps > .1).astype(np.uint8)); corps *= (lab == 1 + st[1:, 4].argmax())
# pas de jour entre le ventre et la queue
plein = (np.maximum(np.maximum(corps, queue), tete) > .5).astype(np.uint8)
cs, _ = cv2.findContours(plein, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE); bouche_ = np.zeros_like(plein); cv2.drawContours(bouche_, cs, -1, 1, -1)
corps = np.maximum(corps, dil(((bouche_ > 0) & (plein == 0)).astype(np.float32), 1) * ero(bouche_.astype(np.float32), 1))
taille['chat-corps'] = sauve('chat-corps', fourrure, corps, q=86)
taille['chat-queue'] = sauve('chat-queue', src, queue, q=86)
taille['chat-tete'] = sauve('chat-tete', src, tete_s, q=88)
taille['chat-oreille'] = sauve('chat-oreille', src, oreille, q=88)

# meuble et bocaux repeints derriere le chat
trou_f = (dil(chat, 2) > .08).astype(np.uint8)
net = cv2.inpaint(rgb8, trou_f, 5, cv2.INPAINT_TELEA).astype(np.float32)
# derriere le chat : les montants et l'ombre de l'etagere, repris des lignes du dessus
haut = (yy < 718) & (yy > 640) & (trou_f > 0) & (xx < 718)
net[haut] = src[yy[haut] - 66 + OY, xx[haut] + OX]
# bas du bocal cache par le chat : son haut, retourne, puis son fond
bocal = (xx >= 721) & (xx < 768) & (yy >= 676) & (yy < 716) & (trou_f > 0)
net[bocal] = src[np.clip(2 * 678 - yy[bocal], 642, 700) + OY, xx[bocal] + OX] * .85
# dessus du meuble : une nappe lisse, ajustee sur le vrai bois tout autour du chat (il s'assombrit vers la droite)
p_dessus = poly((634, 731), (668, 720), (832, 716), (832, 756), (699, 757), (640, 737))
dessus = (p_dessus > .5) & (trou_f > 0)
sain = (ero(p_dessus, 2) > .5) & (dil(chat, 3) < .05) & (L < 95) & ((xx < 700) | (yy > 745) | (xx > 806))
base = lambda x, y: np.stack([np.ones_like(x), x, y, x * x, x * y], -1)
u, v_ = (xx - 730) / 100., (yy - 737) / 20.
coef = np.linalg.lstsq(base(u[sain], v_[sain]), src[sain], rcond=None)[0]
bois = np.clip(base(u, v_) @ coef, src[sain].min(0), src[sain].max(0))
grain = flou(np.random.RandomState(1).normal(0, 4, (H, W)).astype(np.float32), .7)
net[dessus] = (bois + grain[..., None])[dessus]
# ombre de contact, sous le ventre et la queue
ombre = flou(np.roll(chat, 3, 0), 3) * (p_dessus > .5)
net = np.where(dessus[..., None], net * (1 - .45 * ombre[..., None]), net)
fin = np.where(flou(trou_f.astype(np.float32), 1)[..., None] > .01, net, src)

# ---- feuillages : decoupes sur la couleur, puis repeints derriere
vert = (((G - R) > 7) & (G > 38) & (G >= B - 12)).astype(np.float32)
feuilles = dict(
    lierre_d=(poly((640, 30), (775, 30), (775, 130), (745, 250), (742, 390), (690, 420), (668, 490), (642, 490), (640, 300), (652, 150)), ),
    lierre_g=(poly((-6, 130), (60, 150), (115, 230), (118, 470), (85, 480), (50, 340), (0, 250)), ),
    plante_a=(poly((-20, 782), (70, 782), (128, 900), (128, 945), (60, 935), (20, 945), (0, 960), (-40, 985), (-70, 960), (-72, 890), (-20, 860)), ),
    plante_b=(poly((75, 725), (190, 725), (255, 815), (262, 890), (215, 897), (125, 893), (78, 870)), ),
    plante_c=(poly((185, 695), (300, 695), (325, 790), (300, 868), (210, 868), (190, 800)), ),
    plante_d=(poly((262, 760), (392, 765), (418, 860), (370, 905), (300, 900), (262, 850)), ))
occupe = np.zeros((H, W), np.float32)
for nom, (p,) in feuilles.items():
    mm = vert * (p > .5) * (1 - poly((20, 630), (120, 630), (120, 768), (102, 802), (36, 802), (20, 768)))
    mm = cv2.morphologyEx(mm, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
    mm = cv2.morphologyEx(mm, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
    n_, lab, st, _ = cv2.connectedComponentsWithStats(mm.astype(np.uint8))
    mm = np.isin(lab, [i for i in range(1, n_) if st[i, 4] > 60]).astype(np.float32)
    al = np.clip(flou(dil(mm, 2), .6), 0, 1) * (1 - occupe)   # +2 px : le trait sombre suit la feuille
    occupe = np.maximum(occupe, dil(mm, 2))
    taille[nom] = sauve(nom.replace('_', '-'), src, al, q=74)
    t = (dil(mm, 3) > .5).astype(np.uint8)
    bouche = cv2.inpaint(np.clip(fin, 0, 255).astype(np.uint8), t, 4, cv2.INPAINT_TELEA).astype(np.float32)
    fin = np.where(t[..., None] > 0, bouche, fin)

# ---- le fond, troue a la place du ciel
taille['avant'] = sauve('avant', fin, 1 - trou, box=(-OX, -OY, W - OX, H - OY), q=70)

# ---- voile de nuit (multiplie) : lampe eteinte
chaud = np.clip((flou(R, 9) - flou(B, 9)) / 70, 0, 1)
clarte = np.clip((flou(L, 9) - 45) / 140, 0, 1)
M = np.stack([np.full((H, W), v, np.float32) for v in (.40, .52, .80)], 2)
M *= (1 - .34 * clarte - .06 * chaud)[..., None]
M *= (1 - .06 * chaud)[..., None] ** np.array([2.5, 1, 0], np.float32)
# l'abat-jour et le pied de la lampe
abat = poly((22, 499), (122, 499), (160, 624), (112, 630), (40, 630), (-20, 624), (-16, 606))
M *= 1 - flou(abat, 2)[..., None] * np.array([.36, .34, .30], np.float32)
# le chat, roux, resterait trop vif
M *= 1 - flou(dil(chat, 1), 2)[..., None] * np.array([.22, .16, .06], np.float32)
# lueur froide qui vient de la fenetre : rebord, mur et plancher devant elle
lueur = np.exp(-(((xx - 425) / 260.) ** 2 + ((yy - 640) / 330.) ** 2))
M *= 1 + lueur[..., None] * np.array([.14, .22, .26], np.float32)
montants = np.clip(flou(poly((250, 150), (575, 150), (578, 690), (246, 690)), 3), 0, 1)
M = M * (1 - montants[..., None]) + montants[..., None] * np.array([.66, .76, .92], np.float32)
M = M * (1 - trou[..., None]) + trou[..., None]
# les fenetres de la ville et les lumieres de la rue restent allumees
ville = (fen > .5) & (yy > 560) & (yy < 672) & (R > 130) & (R > B + 25)
ville = flou(dil(ville.astype(np.float32), 1), 1)
M = M * (1 - ville[..., None]) + ville[..., None]
M = flou(M, 1.0)
taille['nuit'] = sauve('nuit', M * 255, np.ones((H, W)), box=(-OX, -OY, W - OX, H - OY), q=78, scale=.5)
json.dump(boites, open(O + '/salon_boites.json', 'w'))
print(taille, sum(taille.values()))
# controle
def voir(nom):
    im = np.asarray(Image.open(A + f'salon-{nom}.webp').convert('RGBA').resize((boites[nom][2] - boites[nom][0], boites[nom][3] - boites[nom][1])))
    return im
v = Image.new('RGB', (W + 832, H), (255, 0, 255))
fd = Image.open(A + 'salon-avant.webp').convert('RGBA'); v.paste(fd, (0, 0), fd)
x = W + 10; y = 10
for nom in [k for k in boites if k not in ('avant', 'nuit', 'ciel')]:
    i = Image.fromarray(voir(nom))
    if nom.startswith('chat'): i = i.resize((i.width * 2, i.height * 2))
    if x + i.width > v.width: x = W + 10; y += 260
    v.paste(i, (x, y), i); x += i.width + 8
os.makedirs(O + '/rig/build', exist_ok=True); v.save(O + '/rig/build/salon_controle.png')
