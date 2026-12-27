"""Outils communs aux scripts de decoupe des decors (<decor>_prep.py) : masques, recalage, calques webp et leurs boites.
Unites : celles du plan de travail (832 x 1248). Les images d'un decor s'appellent <StagePlace>-<nom>.webp."""
import json
import os

import cv2
import numpy as np
from PIL import Image

O = os.path.dirname(os.path.abspath(__file__))
A = O + '/rig/assets/'


def lis(n):
    return np.asarray(Image.open(f'{O}/ref/{n}.webp').convert('RGB')).astype(np.float32)


def ell(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def dil(m, r):
    return cv2.dilate(m, ell(r))


def ero(m, r):
    return cv2.erode(m, ell(r))


def flou(m, s):
    return cv2.GaussianBlur(m, (0, 0), s)


def lisse(m, a, b):
    return np.clip((m - a) / (b - a), 0, 1)


def poly(forme, *pts):
    m = np.zeros(forme[:2], np.uint8)
    cv2.fillPoly(m, [np.round(np.array(pts, np.float32) * 8).astype(np.int32)], 255, cv2.LINE_AA, 3)
    return m.astype(np.float32) / 255


def disque(forme, x, y, rx, ry=None):
    t = np.linspace(0, 2 * np.pi, 96, endpoint=False)
    return poly(forme, *zip(x + rx * np.cos(t), y + (ry or rx) * np.sin(t)))


def grille(forme):
    yy, xx = np.mgrid[:forme[0], :forme[1]].astype(np.float32)
    return xx, yy


def cale(im, ref):
    """Recale im (la meme peinture, retouchee) sur ref : petite echelle et petit decalage."""
    g = [cv2.GaussianBlur(cv2.cvtColor(v.astype(np.uint8), cv2.COLOR_RGB2GRAY), (0, 0), 1.2) for v in (ref, im)]
    g = [cv2.magnitude(cv2.Sobel(v, cv2.CV_32F, 1, 0), cv2.Sobel(v, cv2.CV_32F, 0, 1)) for v in g]
    M = np.eye(2, 3, dtype=np.float32)
    score, M = cv2.findTransformECC(g[0], g[1], M, cv2.MOTION_AFFINE, (3, 200, 1e-6), None, 5)
    print('recalage', np.round(M, 4).tolist(), 'score', round(score, 3))
    return cv2.warpAffine(im, M, (ref.shape[1], ref.shape[0]), flags=cv2.INTER_CUBIC | cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)


def coupe(src, pts, bande=4, trous=(), bord=1.7):
    """Contour releve a la main, recale sur le trait par GrabCut dans une bande etroite."""
    H, W = src.shape[:2]
    p = poly(src.shape, *pts)
    for t in trous:
        p = p * (1 - poly(src.shape, *t))
    m = np.full((H, W), cv2.GC_BGD, np.uint8)
    m[dil(p, bande) > .5] = cv2.GC_PR_BGD
    m[p > .5] = cv2.GC_PR_FGD
    m[ero(p, bande) > .5] = cv2.GC_FGD
    x0, y0 = [max(0, int(min(q[i] for q in pts)) - 40) for i in (0, 1)]
    x1, y1 = min(W, int(max(q[0] for q in pts)) + 40), min(H, int(max(q[1] for q in pts)) + 40)
    c = np.ascontiguousarray(m[y0:y1, x0:x1])
    cv2.grabCut(np.ascontiguousarray(src[y0:y1, x0:x1, ::-1].astype(np.uint8)), c, None, np.zeros((1, 65)), np.zeros((1, 65)), 4, cv2.GC_INIT_WITH_MASK)
    o = np.zeros((H, W), np.float32)
    o[y0:y1, x0:x1] = np.isin(c, (cv2.GC_FGD, cv2.GC_PR_FGD))
    return lisse(flou(cv2.morphologyEx(o, cv2.MORPH_OPEN, ell(2)), bord), .22, .78)


def propre(col, a, r=5):
    """Etale la couleur du dedans sous le bord : pas de lisere du fond d'origine."""
    plein = (a > .97).astype(np.float32)
    k = plein[..., None]
    som, n = flou(col * k, r), flou(plein, r)[..., None]
    return np.where((a > .97)[..., None], col, np.where(n > 1e-3, som / np.maximum(n, 1e-3), col))


def efface(col, m, r=7):
    """Repeint sous le masque a partir du tour."""
    return cv2.inpaint(np.clip(col, 0, 255).astype(np.uint8), (m > .02).astype(np.uint8) * 255, r, cv2.INPAINT_TELEA).astype(np.float32)


def raccorde(im, k):
    """Rend une bande periodique en largeur : ses k derniers pixels se fondent dans les premiers."""
    w = im.shape[1] - k
    t = np.linspace(0, 1, k, dtype=np.float32)[None, :, None]
    out = im[:, :w].copy()
    out[:, :k] = im[:, w:] * (1 - t) + im[:, :k] * t
    return out


class Calques:
    """Ecrit les calques d'un decor et retient leurs boites."""

    def __init__(self, lieu, boites):
        self.lieu, self.fichier, self.boites, self.tailles = lieu, boites, {}, {}
        for f in os.listdir(A):
            if f.startswith(lieu + '-') and '-det-' not in f:      # -det- : details_prep.py
                os.remove(A + f)

    def sauve(self, nom, col, a=None, box=None, q=86, scale=1.0, aq=80):
        a = np.ones(col.shape[:2], np.float32) if a is None else np.clip(a, 0, 1)
        H, W = a.shape
        if box is None:
            ys, xs = np.where(a > .02)
            box = (max(0, xs.min() - 2), max(0, ys.min() - 2), min(W, xs.max() + 3), min(H, ys.max() + 3))
        x0, y0, x1, y1 = map(int, box)
        self.boites[nom] = [x0, y0, x1, y1]
        c, al = np.clip(col[y0:y1, x0:x1], 0, 255), a[y0:y1, x0:x1]
        im = Image.fromarray(c.astype(np.uint8)) if al.min() >= .999 else Image.fromarray(np.dstack([c, al * 255]).astype(np.uint8))
        if scale != 1:
            im = im.resize((max(1, round((x1 - x0) * scale)), max(1, round((y1 - y0) * scale))), Image.LANCZOS)
        f = A + f'{self.lieu}-{nom}.webp'
        im.save(f, quality=q, method=6, alpha_quality=aq)
        self.tailles[nom] = os.path.getsize(f)

    def fini(self):
        json.dump(self.boites, open(f'{O}/{self.fichier}', 'w'), indent=1)
        print(self.lieu, {k: f'{v // 1024} ko' for k, v in self.tailles.items()}, 'total', sum(self.tailles.values()) // 1024, 'ko')
