# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""Le ciel du vaisseau, calcule : voie lactee, aurore et meteore image par image, soleil qui se leve sur l'horizon,
trainees du grand bond, reacteur de la navette.
Sortie : rig/assets/deepSpace-ciel-*.webp et deepSpace_ciel.json (leurs boites, dans le plan ou autour de leur pivot).
A lancer apres deepSpace_prep.py, qui efface les images du lieu.
uv run deepSpace_ciel_prep.py [planche.png]"""
import sys

from prep_outils import *

CX, CY, R = 545, 1950, 1483                 # la planete (84_deepSpace.py)
TAU = 2 * np.pi
SORTIE = {}
VUES = []                                   # pour la planche


def horizon(x):
    return CY - np.sqrt(R ** 2 - (x - CX) ** 2)


def garde(nom, col, a, box, q=80, aq=70):
    """col 0..255 et a 0..1, dessines a l'echelle qu'on veut dans `box` (x0, y0, x1, y1).
    a None : une lumiere sur fond noir, sans alpha (un alpha comprime ferait des paliers dans les degrades)."""
    if a is None:
        im = Image.fromarray(np.clip(col + np.random.default_rng(1).uniform(0, 1, col.shape[:2])[..., None] * (col > .4), 0, 255).astype(np.uint8))
    else:
        im = Image.fromarray(np.dstack([np.clip(col, 0, 255), np.clip(a, 0, 1) * 255]).astype(np.uint8))
    f = f'{A}deepSpace-ciel-{nom}.webp'
    im.save(f, quality=min(94, q + 18), method=6, alpha_quality=aq)
    SORTIE[nom] = dict(box=[round(v, 1) for v in box], ko=round(os.path.getsize(f) / 1024, 1))
    VUES.append((nom, np.asarray(im.convert('RGBA')).astype(np.float32)))


def lumiere(rgb):
    """Une lumiere (rgb 0..1 et plus) sur fond noir : posee en `screen`, elle s'ajoute sans noircir."""
    return (1 - np.exp(-1.25 * np.maximum(rgb, 0))) * 255, None


def bruit(forme, pas, graine):
    """Bruit lisse, une maille de `pas` px."""
    r = np.random.default_rng(graine)
    h, w = forme
    return cv2.resize(r.random((int(h / pas) + 3, int(w / pas) + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC)


def nuage(forme, pas, graine, etages=5):
    s = sum(bruit(forme, max(1.5, pas / 2 ** k), graine + k) * .5 ** k for k in range(etages))
    return s / sum(.5 ** k for k in range(etages))


C = lambda h: np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


# ---------------------------------------------------------------- la voie lactee, en travers du ciel
def voie():
    L, H = 700, 350
    xx, yy = grille((H, L))
    g = np.radians(-27)
    u, v = (xx - L / 2) * np.cos(g) + (yy - H / 2) * np.sin(g), -(xx - L / 2) * np.sin(g) + (yy - H / 2) * np.cos(g)
    v = v + 26 * (nuage((H, L), 130, 3, 3) - .5) * 2
    bras = np.exp(-(v / 62) ** 2) * (.45 + .9 * nuage((H, L), 70, 20))
    coeur = np.exp(-(v / 30) ** 2 - ((u + 40) / 190) ** 2) * (.5 + .8 * nuage((H, L), 34, 40))
    # les poussieres : des bras sombres le long de l'axe
    pous = lisse(nuage((H, L), 60, 60), .47, .62) * np.exp(-((v - 5) / 34) ** 2)
    bras, coeur = bras * (1 - .72 * pous), coeur * (1 - .85 * pous)
    # peint a la gouache : des aplats qui se fondent
    aplat = lambda m, n: .55 * m + .45 * (np.floor(m * n) + lisse(m * n % 1, .3, .7)) / n
    bras, coeur = aplat(np.clip(bras, 0, 1), 6), aplat(np.clip(coeur, 0, 1), 6)
    teinte = nuage((H, L), 150, 80, 2)[..., None]
    rgb = bras[..., None] * (C('#2E5C8C') * teinte + C('#5B4C94') * (1 - teinte)) * .95 + coeur[..., None] * C('#E8B8A0') * .62
    rose = np.exp(-(((u - 110) / 60) ** 2 + ((v + 14) / 24) ** 2)) * nuage((H, L), 26, 95)
    rgb += rose[..., None] * C('#C85A86') * .55
    r = np.random.default_rng(8)
    grains = np.zeros((H, L), np.float32)
    n = 5200
    gx, gy = r.integers(0, L, n), r.integers(0, H, n)
    garder = r.random(n) < np.clip(bras * 1.1, 0, 1)[gy, gx]
    grains[gy[garder], gx[garder]] = r.random(garder.sum()) ** 3 * 1.1
    rgb += (flou(grains, .55) * 2.1)[..., None] * C('#E4EEFF')
    bord = lisse(xx, 0, 110) * lisse(L - xx, 0, 110) * lisse(yy, 0, 40) * lisse(H - yy, 0, 70)
    col, a = lumiere(rgb * bord[..., None])
    garde('voie', col, a, (-L / 2, -H / 2, L / 2, H / 2), q=82)


# ---------------------------------------------------------------- l'aurore : un rideau plisse, fait de milliers de rayons
def aurore(nb=16, e=.62):
    x0, y0, x1, y1 = 150, 270, 650, 520
    W, H = round((x1 - x0) * e), round((y1 - y0) * e)
    Y = np.arange(H, dtype=np.float32)[:, None] / e + y0
    X = np.arange(W, dtype=np.float32)[None] / e + x0
    s = np.linspace(-.12, 1.12, 1500)
    for i in range(nb):
        t = TAU * i / nb
        rgb = np.zeros((H, W, 3), np.float32)
        for k, (dy, force, g) in enumerate(((0, 1, 0), (-9, .55, 2.4))):
            # le pli : ou il revient sur lui-meme, les rayons s'empilent et brillent
            x = x0 + (x1 - x0) * s + 30 * np.sin(TAU * 2.1 * s + t + g) + 15 * np.sin(TAU * 5.3 * s - t + 1 + g) + 5 * np.sin(TAU * 12 * s + 2 * t + g)
            pied = horizon(np.clip(x, 100, 700)) - 5 + dy + 7 * np.sin(TAU * 2.1 * s + t + g + 1.2)
            haut = 62 + 26 * np.sin(TAU * 1.4 * s - t + g) + 15 * np.sin(TAU * 7 * s + 2 * t + 2 * g) + 9 * np.sin(TAU * 23 * s - t)
            rai = .55 + .25 * np.sin(TAU * 9 * s + t + g) + .2 * np.sin(TAU * 31 * s - 2 * t) + .16 * np.sin(TAU * 57 * s + 3 * t + g)
            houle = np.clip(.62 + .5 * np.sin(TAU * 1.05 * s - t + 2 * g), .08, 1.2)
            F = np.clip(rai, .05, 1.4) * houle * force
            cle = np.round((x - x0) * e).astype(int)
            colonnes = np.zeros((H, W), np.float32)
            violet = np.zeros((H, W), np.float32)
            for c, p, h, f in zip(cle, pied, haut, F):
                if not 0 <= c < W:
                    continue
                d = (p - Y[:, 0]) / h
                pro = np.where(d < 0, np.exp(-(d * 9) ** 2), np.exp(-d * 1.75)) * np.clip((2.1 - d) / .8, 0, 1)
                colonnes[:, c] += f * pro
                violet[:, c] += f * pro * np.clip(d - .45, 0, 1.4)
            colonnes, violet = [cv2.GaussianBlur(m, (0, 0), sigmaX=1.15, sigmaY=.8) for m in (colonnes, violet)]
            rgb += (colonnes[..., None] * (.62 * C('#38F2A0') + .38 * C('#46D8E8') * lisse(Y, 520, 380)[..., None]) * .15 + violet[..., None] * C('#A86CF0') * .24)
        rgb += flou(rgb, 9) * .5
        rgb *= (lisse(X, x0, x0 + 40) * lisse(x1 - X, 0, 40) * lisse(Y, y0, y0 + 30))[..., None]
        col, a = lumiere(rgb)
        garde(f'aurore-{i}', col, a, (x0, y0, x1, y1), q=72)


# ---------------------------------------------------------------- le meteore : il s'allume, se brise, et sa trainee se tord
def meteore(nb=20, e=.72):
    x0, y0, x1, y1 = 200, 175, 640, 440
    W, H = round((x1 - x0) * e), round((y1 - y0) * e)
    P0, P1 = np.array([628., 188.]), np.array([252., 396.])
    axe = (P1 - P0) / np.hypot(*(P1 - P0))
    nor = np.array([-axe[1], axe[0]])
    xx, yy = grille((H, W))
    xx, yy = xx / e + x0, yy / e + y0
    r = np.random.default_rng(12)
    T0, ips = .92, 16
    chemin = lambda q: P0 + (P1 - P0) * np.clip(q, 0, 1) ** .86
    eclats = [(r.uniform(.42, .8), r.uniform(-26, 26), r.uniform(.55, .9), r.uniform(.5, 1)) for _ in range(9)]
    for i in range(nb):
        t = (i + .6) / ips
        rgb = np.zeros((H, W, 3), np.float32)
        q = np.linspace(0, min(1, t / T0), 260)
        # la trainee : chaque point s'est allume a son instant, il refroidit et le vent le deporte
        age = t - q * T0
        base = P0 + (P1 - P0) * (q ** .86)[:, None]
        vent = (9 * np.sin(q * 9 + 1) + 5 * np.sin(q * 23)) * np.clip(age - .12, 0, 2) ** 1.2
        pts = base + nor * vent[:, None]
        eclat = np.sin(np.pi * np.clip(q, 0, 1) ** 1.25) ** .7 * (.75 + .5 * np.sin(q * 40) ** 2 * (q > .4))
        for (px, py), a, f in zip(pts, age, eclat):
            for large, chaud, vie, c in ((1.5 + 1.2 * a, 1.0, .2, '#FFF6DC'), (3.2 + 5 * a, .42, .42, '#78E6D0'), (5 + 9 * a, .16, .75, '#6FA0FF')):
                m = f * chaud * np.exp(-a / vie)
                if m < .012:
                    continue
                X, Yy, b = round((px - x0) * e), round((py - y0) * e), int(3 * large * e) + 2
                ya, yb, xa, xb = max(0, Yy - b), min(H, Yy + b + 1), max(0, X - b), min(W, X + b + 1)
                if ya >= yb or xa >= xb:
                    continue
                g = np.exp(-((xx[ya:yb, xa:xb] - px) ** 2 + (yy[ya:yb, xa:xb] - py) ** 2) / (2 * large ** 2))
                rgb[ya:yb, xa:xb] += (g * m * .5)[..., None] * C(c)
        if t < T0:
            k = t / T0
            h = chemin(k)
            f = np.sin(np.pi * min(1, k * 1.02) ** 1.3) ** .6
            d2 = (xx - h[0]) ** 2 + (yy - h[1]) ** 2
            rgb += np.exp(-d2 / (2 * (3.4 * f + .8) ** 2))[..., None] * 2.6 * f + np.exp(-np.sqrt(d2) / (11 * f + 2))[..., None] * C('#BFF0FF') * .85 * f
        for ne, dev, vit, gros in eclats:
            v = t - ne * T0
            if 0 < v < .5:
                p = chemin(ne) + axe * (v * 330 * vit) + nor * dev * v * 2.1 + np.array([0, 60 * v * v])
                f = gros * (1 - v / .5)
                for j in range(6):
                    c = p - axe * j * 3.2 * vit
                    rgb += np.exp(-((xx - c[0]) ** 2 + (yy - c[1]) ** 2) / (2 * 1.25 ** 2))[..., None] * C('#FFC98A') * f * (1 - j / 6) * 1.1
        col, a = lumiere(rgb)
        garde(f'meteore-{i}', col, a, (x0, y0, x1, y1), q=66, aq=50)


# ---------------------------------------------------------------- le soleil, vu de l'horizon : (dx le long de l'arc, h au-dessus)
def arc(demi, bas, haut, e):
    """Une boite autour du haut de la planete, le centre du monde a son centre : on la tourne pour suivre l'horizon."""
    y0, y1 = -(R + haut), -(R - bas) * np.cos(demi / R) + 0
    W, H = round(2 * demi * e), round((y1 - y0) * e)
    xx, yy = grille((H, W))
    xx, yy = xx / e - demi, yy / e + y0
    rr = np.sqrt(xx ** 2 + yy ** 2)
    return R * np.arctan2(xx, -yy), rr - R, (-demi, y0, demi, y1)


def soleil():
    # l'aube : un fil d'or au ras de la planete, puis l'orange, le rose et le bleu de l'air
    dx, h, box = arc(430, 30, 130, .6)
    loin = np.sqrt(dx ** 2 + 26 ** 2) - 26
    rgb = (np.exp(-loin / 95) * np.exp(-(np.maximum(h, 0) / (5 + 22 * np.exp(-loin / 70))) ** 1.3))[..., None] * C('#FFCB66') * .9
    rgb += (np.exp(-loin / 150) * np.exp(-np.maximum(h - 3, 0) / (9 + 26 * np.exp(-loin / 120))))[..., None] * C('#FF7E2E') * 1.15
    rgb += (np.exp(-loin / 210) * np.exp(-np.maximum(h - 10, 0) / 26))[..., None] * C('#E04E78') * .5
    rgb += (np.exp(-loin / 290) * np.exp(-np.maximum(h, 0) / 42))[..., None] * C('#5CC2F2') * .22
    rgb *= (lisse(h, -9, 1) * lisse(430 - loin, 0, 90) * lisse(130 - h, 0, 50))[..., None]
    garde('aube', *lumiere(rgb), box, q=74, aq=70)
    # le jour sur la mer : la lumiere rase, puis le chemin de paillettes sous le soleil
    dx, h, box = arc(400, 215, 6, .8)
    b = -h
    forme = h.shape
    rgb = (np.exp(-np.abs(dx) / 230) * np.exp(-b / 80))[..., None] * C('#3FA9D0') * .5
    rgb += (np.exp(-(dx / (34 + b * .5)) ** 2) * np.exp(-b / 62))[..., None] * C('#FF9448') * .7
    r = np.random.default_rng(5)
    pail = np.zeros(forme, np.float32)
    for _ in range(620):
        pb = 205 * r.random() ** 1.5 + 2
        px = r.normal(0, 9 + pb * .33)
        lon, ep = 2 + pb * .07 * r.uniform(.5, 1.6), .5 + pb * .006
        pail += np.exp(-((dx - px) / lon) ** 2 - ((b - pb) / ep) ** 2) * r.uniform(.35, 1) * np.exp(-pb / 120)
    rgb += np.clip(pail, 0, 1.3)[..., None] * C('#FFDC96') * 1.1
    rgb *= (lisse(b, -1, 3) * lisse(400 - np.abs(dx), 0, 90) * lisse(215 - b, 0, 50))[..., None]
    garde('mer', *lumiere(rgb), box, q=72, aq=60)
    # l'eclat du disque, deux dessins qui se relaient
    n, e = 420, .62
    for k, graine in enumerate((4, 9)):
        N = round(n * e)
        xx, yy = grille((N, N))
        xx, yy = xx / e - n / 2, yy / e - n / 2
        d, ang = np.hypot(xx, yy), np.arctan2(yy, xx)
        r = np.random.default_rng(graine)
        rgb = np.exp(-(d / 13) ** 4)[..., None] * C('#FFF6DA') * 4 + np.exp(-d / 15)[..., None] * C('#FFD27A') * 1.5 + np.exp(-d / 58)[..., None] * C('#FF8A38') * .62
        # des rayons inegaux et mous, comme au pinceau
        for j in range(9):
            a0 = TAU * (j + r.uniform(-.42, .42)) / 9
            long_, large = r.uniform(46, 125), r.uniform(.05, .13)
            da = np.abs(np.angle(np.exp(1j * (ang - a0))))
            rgb += (np.exp(-(da / large) ** 2) * np.exp(-(d / long_) ** 1.4) * lisse(d, 5, 40))[..., None] * C('#FFB765') * r.uniform(.14, .34)
        rgb *= lisse(n / 2 - d, 0, 60)[..., None]
        garde(f'eclat-{k}', *lumiere(rgb), (-n / 2, -n / 2, n / 2, n / 2), q=78, aq=75)


# ---------------------------------------------------------------- le grand bond : chaque etoile file le long de son arc
def bond(terre):
    demi, haut, e = 400, 352, 1.
    y0, y1 = -(R + haut), -(R + 4) * np.cos(demi / R)
    W, H = round(2 * demi * e), round((y1 - y0) * e)
    xx, yy = grille((H, W))
    xx, yy = xx / e - demi, yy / e + y0
    r = np.random.default_rng(21)
    F = 3                                   # dessines trois fois plus grands, puis reduits : un trait lisse
    rgb = np.zeros((H * F, W * F, 3), np.float32)
    demi_tour = np.radians(12)
    bande = R * demi_tour - 0
    for _ in range(230):
        a, h = r.uniform(-1, 1) * bande, 8 + 335 * r.random() ** .85
        long_, ep, f = r.uniform(26, 150) * (.5 + h / 260), r.choice((.55, .8, 1.2, 1.9), p=(.4, .3, .2, .1)), r.uniform(.4, 1.1)
        c = C(r.choice(('#DDEBFF', '#9CCBFF', '#7FB2FF', '#FFE6BE', '#C6B4FF')))
        q = np.linspace(0, 1, 24)
        th = (a + (q - .5) * long_) / R
        pts = np.stack([(R + h) * np.sin(th) - (-demi), -(R + h) * np.cos(th) - y0], 1) * e * F
        for (ax, ay), (bx, by), k in zip(pts[:-1], pts[1:], q[1:]):
            cv2.line(rgb, (round(ax * 16), round(ay * 16)), (round(bx * 16), round(by * 16)), tuple(float(v) for v in c * f * ((1 - k) ** 1.4) * min(1, ep / .8)), max(2, round(ep * F)), cv2.LINE_8, 4)
    rgb = cv2.resize(rgb, (W, H), interpolation=cv2.INTER_AREA)
    rgb = flou(rgb, .45) * 1.6 + flou(rgb, 3.2) * .9
    garde('bond', *lumiere(rgb), (-demi, y0, demi, y1), q=74, aq=60)
    # la planete qui defile : la meme, filee le long de l'arc
    im = np.asarray(Image.open(A + 'deepSpace-terre.webp').convert('RGBA')).astype(np.float32)
    bx0, by0, bx1, by1 = terre
    h_, w_ = im.shape[:2]
    X, Y = grille((h_, w_))
    X, Y = X * (bx1 - bx0) / w_ + bx0 - CX, Y * (by1 - by0) / h_ + by0 - CY
    ray, th = np.hypot(X, Y), np.arctan2(X, -Y)
    plein = propre(im[..., :3], im[..., 3] / 255, 9)
    som = np.zeros_like(plein)
    for d in np.linspace(-.075, .075, 41):
        mx = ((ray * np.sin(th + d) + CX - bx0) * w_ / (bx1 - bx0)).astype(np.float32)
        my = ((-ray * np.cos(th + d) + CY - by0) * h_ / (by1 - by0)).astype(np.float32)
        som += cv2.remap(plein, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    garde('terre-filee', cv2.resize(som / 41 * 1.12, None, fx=.6, fy=.6, interpolation=cv2.INTER_AREA),
          cv2.resize(im[..., 3] / 255, None, fx=.6, fy=.6, interpolation=cv2.INTER_AREA), terre, q=78, aq=80)


# ---------------------------------------------------------------- le reacteur de la navette : une flamme et son sillage
def reacteur(nb=8, e=1.3):
    x0, y0, x1, y1 = -212, -24, 6, 24
    W, H = round((x1 - x0) * e), round((y1 - y0) * e)
    xx, yy = grille((H, W))
    d, y = -(xx / e + x0), yy / e + y0
    for i in range(nb):
        t = TAU * i / nb
        onde = np.clip(d / 90, 0, 1.6) * (1.8 * np.sin(d * .11 + 2 * t) + 1.1 * np.sin(d * .23 + 3 * t + 1))
        yo = y - onde
        coeur = np.exp(-(yo / (4.6 * np.exp(-d / 46) + .8)) ** 2) * np.exp(-d / (30 + 5 * np.sin(2 * t))) * (.85 + .3 * np.cos(d * .42 - 1.2) * np.exp(-d / 40))
        flamme = np.exp(-(yo / (7.5 * np.exp(-d / 85) + 1.4)) ** 2) * np.exp(-d / 42) * (1 + .18 * np.sin(d * .19 + t * 3))
        sillage = np.exp(-(yo / (4 + d * .035)) ** 2) * np.exp(-d / 88) * (.75 + .25 * np.sin(d * .13 + t))
        rgb = coeur[..., None] * C('#FFFBE4') * 2.4 + flamme[..., None] * C('#FF9C4A') * 1.2 + sillage[..., None] * C('#69B8F4') * .62
        rgb *= (lisse(d, -3, 2) * lisse(212 - d, 0, 60) * lisse(24 - np.abs(y), 0, 6))[..., None]
        garde(f'jet-{i}', *lumiere(rgb), (x0, y0, x1, y1), q=70, aq=55)


if __name__ == '__main__':
    for f in os.listdir(A):
        if f.startswith('deepSpace-ciel-'):
            os.remove(A + f)
    voie()
    aurore()
    meteore()
    soleil()
    bond(json.load(open(O + '/deepSpace_boites.json'))['terre'])
    reacteur()
    json.dump({k: v['box'] for k, v in SORTIE.items()}, open(O + '/deepSpace_ciel.json', 'w'), indent=1)
    familles = {}
    for k, v in SORTIE.items():
        familles.setdefault(k.split('-')[0], []).append(v['ko'])
    print({k: f'{sum(v):.0f} ko' for k, v in familles.items()}, 'total', round(sum(v['ko'] for v in SORTIE.values())), 'ko')
    if len(sys.argv) > 1:
        fond = np.array([13, 30, 48], np.float32)
        choix = [v for v in VUES if v[0].split('-')[-1] in ('voie', 'aube', 'mer', 'bond', 'filee', '0', '3', '6', '9', '12', '15', '18')]
        Wp, x, y, ligne = 1500, 0, 0, 0
        pl = np.zeros((4000, Wp, 3), np.float32)
        for nom, v in choix:
            h, w = v.shape[:2]
            if x + w > Wp:
                x, y, ligne = 0, y + ligne + 6, 0
            a = v[..., 3:] / 255
            pl[y:y + h, x:x + w] = 255 - (255 - fond) * (255 - v[..., :3] * a) / 255
            x, ligne = x + w + 6, max(ligne, h)
        Image.fromarray(np.clip(pl[:y + ligne], 0, 255).astype(np.uint8)).save(sys.argv[1])
