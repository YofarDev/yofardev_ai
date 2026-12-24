# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""La flamme, calculee puis tracee image par image, comme sur cellulo.
Des filets de gaz partent des buches, montent dans un champ de vitesse periodique, ondulent, s'amincissent et se detachent.
Leur reunion lissee donne le contour ; trois versions plus minces et plus courtes donnent les aplats interieurs.
Sortie : feu3.json (chemins des images : boucle puis flambee) et lib/features/avatar/domain/services/stage_life/fire_frames.dart (hauteur, penchant, clarte).
uv run feu3_prep.py [--film]   (--film : apercu sim.mp4 dans rig/build/film/, sans passer par Rive)
uv run feu3_prep.py --essai    (une image sur trois, planche sim.png seulement : pour regler vite)"""
import json, os, re, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
import cv2
import numpy as np

O = os.path.dirname(os.path.abspath(__file__))
FPS, NB, NF = 20, 80, 46          # images par seconde, images de la boucle, images de la flambee
T, F0 = NB / FPS, 0               # duree de la boucle ; la flambee part de l'image F0 et y revient (a NF pres)
DT = 1 / 120
TAU = 2 * np.pi
AMAX = 1.5                        # age maximal d'une particule
BASE = (656, 934)
#        x   largeur vie  graine
FILETS = [(-64, 15, .44, 1), (-49, 22, .62, 2), (-31, 29, .80, 3), (-11, 36, 1.00, 4), (9, 38, 1.06, 5),
          (30, 30, .84, 6), (49, 22, .66, 7), (65, 15, .46, 8)]
BANDES = [(1.0, 1.0, 0.), (.76, .82, 1.), (.52, .62, 1.6)]   # largeur, vie, retrait en px
PAS = 2.0
X = np.arange(-150, 150, PAS, 'f4'); Y = np.arange(-14, 540, PAS, 'f4')


def flambee(t):
    """0..1 : l'afflux de gaz quand on remue les braises (t compte depuis le debut de la flambee)."""
    return np.where((t > 0) & (t < 1.0), np.clip(t / .10, 0, 1) * np.clip((1.0 - t) / .62, 0, 1) ** 1.2, 0)


def souffle(t, g):
    """Debit d'un filet, 0..1, periodique : il se coupe par moments, ce qui detache la pointe."""
    r = np.random.default_rng(g)
    s = sum(a * np.sin(TAU * n * t / T + p) for n, a, p in zip(r.permutation([3, 5, 7, 8, 9, 11])[:4], (.36, .32, .30, .26), r.uniform(0, TAU, 4)))
    return np.clip(.80 + .52 * s, .16, 1.16)


ONDES = [  # nombre de tours par boucle, longueur d'onde px, amplitude px/s, phase, dephasage en x
    (5, 250, 44, .3, .018), (7, 172, 40, 2.1, -.026), (11, 108, 36, 4.0, .040), (3, 400, 20, 1.2, .01), (17, 66, 24, 5.1, .06)]


def vitesse(x, y, t, e):
    monte = (150 + 250 * (1 - np.exp(-y / 120))) * (1 + .34 * e)
    g = np.clip(y / 130, 0, 1) - .45 * np.clip((y - 190) / 170, 0, 1)
    vx = sum(A * np.sin(TAU * y / L - TAU * n * t / T + p + dx * x) for n, L, A, p, dx in ONDES) * g
    vx = vx - x * (.05 + .95 * np.clip((y - 50) / 150, 0, 1))      # l'air aspire resserre la flamme
    return vx, monte + 40 * np.sin(TAU * 4 * t / T + x * .06) * g


def trajectoires(t0, t1, flamb):
    """position de chaque particule emise a tau, a tout age : X[filet, tau, age]."""
    taus = np.arange(round((t0 - AMAX) / DT), round(t1 / DT) + 1) * DT
    n = round(AMAX / DT)
    x = np.array([f[0] for f in FILETS], 'f8')[:, None] + 3 * np.sin(TAU * 6 * taus / T + np.arange(len(FILETS))[:, None] * 1.9)
    y = np.zeros_like(x) - 4
    P = np.empty((len(FILETS), len(taus), n, 2), 'f4')
    for k in range(n):
        P[:, :, k, 0], P[:, :, k, 1] = x, y
        t = taus + k * DT
        vx, vy = vitesse(x, y, t, flambee(t) if flamb else 0)
        x = x + vx * DT; y = y + vy * DT
    return taus, P


def champ(args):
    t, flamb = args
    taus, P = trajectoires(t, t, flamb)
    n = P.shape[2]
    ages = np.arange(n) * DT
    out = [[] for _ in BANDES]
    for i, (x0, R, vie, g) in enumerate(FILETS):
        em = t - ages
        j = np.clip(len(taus) - 1 - np.arange(n), 0, None)
        px, py = P[i, j, np.arange(n), 0], P[i, j, np.arange(n), 1]
        s = souffle(em, g)
        e = flambee(em) if flamb else np.zeros(n)
        L = vie * (.42 + .62 * s) * (1 + .34 * e)
        W = R * (.60 + .42 * s) * (1 + .34 * e)
        u = [ages / (L * kv) for _, kv, _ in BANDES]
        r = np.stack([W * kw * np.minimum(.74 + q * 1.5, 1) * np.clip(1 - q, 0, 1) ** 1.02 - ret for q, (kw, _, ret) in zip(u, BANDES)], 1).astype('f4')
        D = np.full((len(BANDES), len(Y), len(X)), -60, 'f4')
        # points regulierement espaces le long du filet : pas de perles la ou il s'etire
        l = np.concatenate([[0], np.cumsum(np.hypot(np.diff(px), np.diff(py)))])
        q = np.arange(0, l[min(n - 1, int(np.count_nonzero(r[:, 0] > .3) and np.nonzero(r[:, 0] > .3)[0][-1]) + 1)], 1.6)
        px, py, r = np.interp(q, l, px), np.interp(q, l, py), np.stack([np.interp(q, l, r[:, b]) for b in range(len(BANDES))], 1)
        for qx, qy, qr in zip(px, py, r):
            if qr[0] < .9: continue
            m = qr[0] + 12
            a0, a1 = int((qx - m - X[0]) / PAS), int((qx + m - X[0]) / PAS) + 2; b0, b1 = max(0, int((qy - m - Y[0]) / PAS)), int((qy + m - Y[0]) / PAS) + 2
            a0 = max(a0, 0)
            d = np.hypot(X[a0:a1] - qx, Y[b0:b1, None] - qy)
            for b in range(len(BANDES)):
                if qr[b] > .7:
                    w = D[b, b0:b1, a0:a1]; np.maximum(w, qr[b] - d, out=w)
        for b in range(len(BANDES)): out[b].append(D[b])
    res = []
    B = .30
    for b in range(len(BANDES)):
        S = np.stack(out[b])
        F = np.log(np.exp(B * S).sum(0)) / B
        res.append(F.astype('f4'))
    # chaque aplat reste a l'interieur du precedent
    for b in range(1, len(BANDES)): res[b] = np.minimum(res[b], res[b - 1] - (3.2 if b == 1 else 2.6))
    return res


def sans_ficelle(F):
    """une pointe trop longue et trop fine s'effile et disparait ; un petit trait isole aussi."""
    m = (F > 0).astype('uint8')
    corps = cv2.morphologyEx(m, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
    loin = cv2.distanceTransform(1 - corps, cv2.DIST_L2, 5) * PAS
    return F - np.clip(loin - 14, 0, None) * .10 - np.clip(Y[:, None] - 290, 0, None) * .055   # la pointe s'effile en montant


def trace(F, mini):
    """contour -> courbes de Bezier (potrace), en unites de la scene."""
    k = 5
    G = cv2.resize(F, None, fx=k, fy=k, interpolation=cv2.INTER_CUBIC)[::-1]
    m = (G > 0).astype('uint8')
    h, w = m.shape
    pbm = b'P4\n%d %d\n' % (w, h) + np.packbits(m, axis=1).tobytes()
    svg = subprocess.run(['potrace', '-b', 'svg', '-a', '1.15', '-O', '9', '-t', str(int(mini * k * k / PAS / PAS)), '-u', '10', '-o', '-', '-'], input=pbm, capture_output=True, check=True).stdout.decode()
    ds = re.findall(r'<path d="([^"]+)"', svg)
    # potrace : y vers le haut, dixiemes de pixel
    e = PAS / k / 10
    ox, oy = X[0] - PAS / 2, -(Y[0] - PAS / 2)
    chemins = []
    for d in ds:
        x = y = 0
        for sous in re.findall(r'[Mm][^Mm]+', d):
            tok = re.findall(r'[MmLlCcZz]|-?\d+', sous)
            i = 0; c = None; segs = []; pt = lambda a, b: (round(ox + a * e, 1), round(oy - b * e, 1))
            while i < len(tok):
                if tok[i].isalpha(): c = tok[i]; i += 1
                if c in 'Zz': continue
                n = {'M': 2, 'm': 2, 'l': 2, 'c': 6, 'L': 2, 'C': 6}[c]
                v = [int(q) for q in tok[i:i + n]]; i += n
                if c == 'M': x, y = v; dep = (x, y); segs.append(('M', pt(x, y)))
                elif c == 'm': x += v[0]; y += v[1]; dep = (x, y); segs.append(('M', pt(x, y))); c = 'l'
                elif c == 'l': x += v[0]; y += v[1]; segs.append(('L', pt(x, y)))
                elif c == 'c':
                    segs.append(('C', pt(x + v[0], y + v[1]), pt(x + v[2], y + v[3]), pt(x + v[4], y + v[5]))); x += v[4]; y += v[5]
            x, y = dep
            chemins.append(segs)
    return chemins


def en_d(chemins):
    f = lambda p: f'{p[0]:g} {p[1]:g}'
    return ' '.join(' '.join(s[0] + ' '.join(f(p) for p in s[1:]) for s in c) + ' Z' for c in chemins)


def image(a):
    F = champ(a)
    F[0] = sans_ficelle(F[0])
    ch = [trace(f, m) for f, m in zip(F, (110, 90, 90))]
    m = F[0] > 0
    yy, xx = np.nonzero(m)
    haut = float(Y[yy.max()]); aire = float(m.sum() * PAS * PAS)
    poids = np.clip(Y[yy], 0, None)
    return dict(d=[en_d(c) for c in ch], n=[sum(len(s) - 1 for s in c) for c in ch], haut=haut, aire=aire,
                x=float((X[xx] * poids).sum() / poids.sum()), y=float(Y[yy].mean()), clair=float((F[2] > 0).sum() * PAS * PAS))


def tout(pas=1):
    boucle = [(i / FPS, False) for i in range(0, NB, pas)]
    flamb = [(F0 / FPS + i / FPS, True) for i in range(1, NF + 1, pas)]
    with ProcessPoolExecutor(3) as ex:
        return list(ex.map(image, boucle + flamb, chunksize=4))


COUL = [(0xF0, 0x90, 0x2E), (0xF8, 0xC0, 0x56), (0xFD, 0xEE, 0xBE)]


def vue(ims, choix, nom, cols=8):
    from PIL import Image
    A = O + '/rig/assets/'
    bg = Image.open(A + 'bg-feu-sans-hibou.webp').convert('RGBA')
    f = Image.open(A + 'feu2-fond.webp'); bg.alpha_composite(f, (540, 600))
    av = Image.open(A + 'feu2-avant.webp')
    x0, y0, x1, y1 = 500, 500, 812, 1000
    def aplat(d, s):
        m = np.zeros(((y1 - y0) * s, (x1 - x0) * s), 'uint8'); polys = []
        for sous in d.split('Z'):
            t = re.findall(r'([MLC])([^MLC]+)', sous); P = []
            for c, v in t:
                q = np.array(v.split(), 'f8').reshape(-1, 2)
                if c == 'C':
                    u = np.linspace(0, 1, 9)[1:, None]; p0 = P[-1]
                    P += list((1-u)**3*p0 + 3*(1-u)**2*u*q[0] + 3*(1-u)*u*u*q[1] + u**3*q[2])
                else: P.append(q[0])
            if P: polys.append(np.round((np.array(P) + BASE - (x0, y0)) * s * 16).astype('i4'))
        cv2.fillPoly(m, polys, 255, cv2.LINE_AA, 4)
        return m.astype('f4') / 255
    out = []
    s = 2
    fond = np.asarray(bg.convert('RGB').crop((x0, y0, x1, y1)).resize(((x1-x0)*s, (y1-y0)*s), 1)).astype('f4')
    dev = Image.new('RGBA', bg.size); dev.paste(av, (462, 862)); dev = np.asarray(dev.crop((x0, y0, x1, y1)).resize(((x1-x0)*s, (y1-y0)*s), 1)).astype('f4')
    for i in choix:
        im = fond.copy(); M = [aplat(d, s) for d in ims[i]['d']]
        for sig, c, k in ((60, (255, 110, 40), .75), (11, (255, 60, 20), .75)):
            h = cv2.GaussianBlur(M[0], (0, 0), sig)[..., None] * k; im = 255 - (255 - im) * (1 - h * np.array(c, 'f4') / 255)
        for m, c in zip(M, COUL): im = im * (1 - m[..., None]) + np.array(c, 'f4') * m[..., None]
        a = dev[..., 3:] / 255; im = im * (1 - a) + dev[..., :3] * a
        out.append(im.astype('uint8'))
    if nom.endswith('.mp4'):
        h, w = out[0].shape[:2]
        p = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{w}x{h}', '-r', str(FPS), '-i', '-', '-pix_fmt', 'yuv420p', nom], stdin=subprocess.PIPE)
        for o in out: p.stdin.write(o.tobytes())
        p.stdin.close(); p.wait()
    else:
        out = [cv2.resize(o, None, fx=.4, fy=.4, interpolation=cv2.INTER_AREA) for o in out]
        L = [np.hstack(out[i:i + cols]) for i in range(0, len(out), cols)]
        Image.fromarray(np.vstack([l for l in L if l.shape == L[0].shape])).save(nom)


def tables(ims):
    """ce que le Dart doit savoir de chaque image, pour que la lumiere suive la vraie flamme."""
    B = ims[:NB]
    moy = lambda k: sum(i[k] for i in B) / NB
    L = lambda nom, v: f'const List<double> {nom} = <double>[' + ', '.join(f'{q:.2f}' for q in v) + '];\n'
    # clarte : l'aire de la flamme et de son coeur, lissee sur trois images
    cl = [.6 * i['aire'] / moy('aire') + .4 * i['clair'] / moy('clair') for i in ims]
    with open(O + '/../../lib/features/avatar/domain/services/stage_life/fire_frames.dart', 'w') as f:
        f.write('// Written by rive/ghibli/feu3_prep.py: do not edit by hand.\n\n')
        f.write('/// The flame drawings: a loop, then the flare a touch starts (it begins at\n/// [fireFlareStart] in the loop and ends in it).\n')
        for nom, v in (('fireFramesPerSecond', FPS), ('fireLoopFrames', NB), ('fireFlareFrames', NF), ('fireFlareStart', F0)): f.write(f'const int {nom} = {v};\n')
        f.write('\n/// How bright each drawing is (1: the loop\'s mean), the flare after the loop.\n' + L('fireFrameGlow', cl))
        f.write('\n/// How high its tip is, in artboard px.\n' + L('fireFrameHeight', [i['haut'] for i in ims]))
        f.write('\n/// How far its top leans to the side, in artboard px.\n' + L('fireFrameLean', [i['x'] for i in ims]))


if __name__ == '__main__':
    essai = '--essai' in sys.argv      # une image sur trois, sans rien ecrire que la planche
    pas = 3 if essai else 1
    ims = tout(pas); nb = len(range(0, NB, pas))
    n = [sum(i['n']) for i in ims]
    print('sommets par image', min(n), sum(n) // len(n), max(n), '| hauteur', *(round(v) for v in np.percentile([i['haut'] for i in ims[:nb]], (0, 50, 100))), 'flambee', round(max(i['haut'] for i in ims)))
    D = O + '/rig/build/film/'; os.makedirs(D, exist_ok=True)
    if essai: vue(ims, [*range(0, 24), *range(nb, nb + 8)], D + 'sim.png')
    else:
        json.dump(ims, open(O + '/feu3.json', 'w'))
        tables(ims)
    if '--film' in sys.argv: vue(ims, [*range(nb), *range(nb), *range(nb, len(ims)), *range(NF, nb)], D + 'sim.mp4')
