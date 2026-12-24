"""Avatar au repos : respiration menee par le Dart, meches du haut et cordons du sweat dans le vent.

Aucun dessin ni couche en plus (la couche Breathe disparait). Tout passe par des os :
- la respiration est une echelle depuis le bas sur le torse (images, lumieres et bras ensemble) + la tete qui monte ;
- chaque meche et chaque cordon est un os "double" qui suit son os d'origine et se decale. Le maillage de l'image
  et les formes de lumiere du module 20 recoivent la meme part de poids : l'ombre ne se decolle pas.
"""
import re

# ---- reglages (unites du plan de travail, pour une valeur 1 envoyee par le Dart)
SOUFFLE_Y, SOUFFLE_X = .0105, .0065   # etirement du torse depuis le bas
SOUFFLE_TETE = 4.8                    # montee de la tete
MECHE, MECHE_BAS = 8.0, 1.7           # bout de meche : vers la droite (sens du vent), et vers le bas
CORDON = 10.0                         # bout de cordon
# meches : (racine, bout, demi-largeur) ; points en pixels visage, comptes depuis le coin de face-hair (408,175)
MECHES = [((270, 195), (80, 140), 85), ((400, 140), (215, 75), 80), ((885, 165), (770, 8), 80),
          ((975, 225), (988, 40), 85), ((1045, 275), (1192, 265), 85)]
# cordons : abscisse en pixels visage, haut et bas de la partie libre
CORDONS = [774, 909]
C_HAUT, C_BAS = 1720, 2025


def applique(g):
    nodes, anims, couches, num, vm, B = g['nodes'], g['anims'], g['couches'], g['num'], g['vm'], g['B']
    cherche, ss, HX, HY = g['cherche'], g['ss'], g['HX'], g['HY']

    # ---- tous les os par leur nom
    os_ = {}

    def parcours(ns):
        for n in ns:
            if 'bone' in n:
                os_[n['bone']] = n
            parcours(n.get('children', []))
    parcours(nodes)

    faits = set()

    def double(base, nom, bind):
        """os `avatar_<nom>__<base>` : enfant de `base`, decale par `bind`."""
        d = f'avatar_{nom}__{base}'
        if d not in faits:
            faits.add(d)
            os_[base].setdefault('children', []).append(dict(group=d + '_g', bind=bind, children=[dict(bone=d, length=10)]))
        return d

    def partage(w, k, nom, bind):
        """donne la part `k` du sommet aux os doubles, en prenant d'abord a l'os dominant (4 os au plus)."""
        w, reste = dict(w), k
        for b, v in sorted(w.items(), key=lambda q: -q[1]):
            if reste <= .004:
                break
            part = min(v, reste)
            reste -= part
            w[b] -= part
            d = double(b, nom, bind)
            w[d] = w.get(d, 0) + part
        t = sorted(((b, v) for b, v in w.items() if v > .004), key=lambda q: -q[1])[:4]
        s = sum(v for _, v in t)
        return {b: round(v / s, 3) for b, v in t}

    def appliquer_skin(skin, parts, nom_bind):
        """parts : pour chaque sommet, (indice de la meche ou du cordon, part)."""
        poids = []
        for w, (i, k) in zip(skin['weights'], parts):
            poids.append(partage(w, k, *nom_bind(i)) if k > .03 else w)
        noms = list(skin['bones'])
        for w in poids:
            noms += [b for b in w if b not in noms]
        return dict(skin, bones=noms, weights=poids)

    pts = lambda d: [(float(a), float(b)) for a, b in re.findall(r'[ML]([-\d.e]+) ([-\d.e]+)', d)]
    lien = lambda prop, dx, dy=0: dict(x={'from': prop, 'map': [-2, 2, -2 * dx, 2 * dx]},
                                       **({'y': {'from': prop, 'map': [-2, 2, -2 * dy, 2 * dy]}} if dy else {}))

    # ================= meches
    def part_meche(x, y):
        best = (0, 0.0)
        for i, (r, t, larg) in enumerate(MECHES):
            (rx, ry), (tx, ty) = [(HX(408 + a), HY(175 + b)) for a, b in (r, t)]
            ux, uy = tx - rx, ty - ry
            n2 = ux * ux + uy * uy
            u = ((x - rx) * ux + (y - ry) * uy) / n2
            d = abs((x - rx) * uy - (y - ry) * ux) / n2 ** .5
            k = ss(0, 1.05, u) * (1 - ss(1.25, 1.7, u)) * (1 - ss(.55, 1.15, d / (larg * .16175)))
            if k > best[1]:
                best = (i, k)
        return best

    img = cherche('face_hair')
    nx, ny = 20, 16                                      # la grille de gen.py (skinned 'face-hair')
    fx0, fy0, fx1, fy1 = B['face-hair']['box']
    a, b, c, d = HX(fx0), HY(fy0), HX(fx1), HY(fy1)
    grille = [[part_meche(a + (c - a) * i / nx, b + (d - b) * j / ny) for i in range(nx + 1)] for j in range(ny + 1)]
    bm = lambda i: (f'm{i}', lien(f'avatar_meche{i}', MECHE, MECHE_BAS))
    img['skin'] = appliquer_skin(img['skin'], [q for ligne in grille for q in ligne], bm)

    def lit_grille(x, y):   # les formes vectorielles suivent exactement ce que fait le maillage de l'image
        u, v = min(nx - 1e-6, max(0, (x - a) / (c - a) * nx)), min(ny - 1e-6, max(0, (y - b) / (d - b) * ny))
        i, j = int(u), int(v)
        u, v = u - i, v - j
        coins = [(grille[j][i], (1 - u) * (1 - v)), (grille[j][i + 1], u * (1 - v)),
                 (grille[j + 1][i], (1 - u) * v), (grille[j + 1][i + 1], u * v)]
        somme = {}
        for (m, k), p in coins:
            somme[m] = somme.get(m, 0) + k * p
        return max(somme.items(), key=lambda q: q[1])

    for q in cherche('li_hair')['children']:
        if 'skin' in q and 'path' in q:
            q['skin'] = appliquer_skin(q['skin'], [lit_grille(x, y) for x, y in pts(q['d'])], bm)

    # ================= cordons
    def part_cordon(px, py):   # px, py en pixels visage
        best = (0, 0.0)
        for i, cx in enumerate(CORDONS):
            h = 1 - ss(24, 62, cx - px) if px < cx else 1 - ss(16, 55, px - cx)
            s = 0 if py <= C_HAUT else min(1, (py - C_HAUT) / (C_BAS - C_HAUT)) ** 1.5
            if py > C_BAS:
                s = 1 - ss(C_BAS, C_BAS + 60, py)
            if h * s > best[1]:
                best = (i, h * s)
        return best

    bc = lambda i: (f'c{i}', lien(f'avatar_cordon{i}', CORDON))
    lignes = [0, 180, 295, 370, 440, 510, 560, 600, 660, 860, 1071]
    for nom in ('hoodie', 'wave_body'):
        n = cherche(nom)
        ix0, iy0, ix1, iy1 = B[nom.replace('_', '-')]['box']
        larg, haut = B[nom.replace('_', '-')]['px']
        cols = sorted({ix0, ix1, *[cx + e for cx in CORDONS for e in (-62, -24, 16, 55)]})
        rows = [1425 + l for l in lignes]
        V = [[round((x - ix0) / (ix1 - ix0) * larg - larg / 2, 2), round((y - iy0) / (iy1 - iy0) * haut - haut / 2, 2)] for y in rows for x in cols]
        nc = len(cols)
        T = []
        for j in range(len(rows) - 1):
            for i in range(nc - 1):
                p = j * nc + i
                T += [[p, p + 1, p + nc], [p + 1, p + nc + 1, p + nc]]
        n['mesh'] = dict(vertices=V, triangles=T)
        fixe = f'avatar_{nom}_fixe'
        porteur = cherche('t_hoodie' if nom == 'hoodie' else 't_wave')
        porteur['children'].append(dict(bone=fixe, position=[0, 0], length=10))
        os_[fixe] = porteur['children'][-1]
        skin = dict(bones=[fixe], weights=[{fixe: 1} for _ in V])
        parts = [part_cordon(x, y) for y in rows for x in cols]
        bn = lambda i, nom=nom: (f'c{i}', lien(f'avatar_cordon{i}', CORDON))
        n['skin'] = appliquer_skin(skin, parts, bn)
        li = cherche('li_' + nom)
        for q in li['children']:
            if 'skin' in q and 'path' in q:   # ombres et liseres (sommets en unites : x2 = pixels visage)
                q['skin'] = appliquer_skin(q['skin'], [part_cordon(x * 2, y * 2) for x, y in pts(q['d'])], bc)

    # ================= respiration
    vm.update(avatar_souffle=num(0))
    for i in range(len(MECHES)):
        vm.update({f'avatar_meche{i}': num(0)})
    for i in range(len(CORDONS)):
        vm.update({f'avatar_cordon{i}': num(0)})

    couches[:] = [c_ for c_ in couches if c_['name'] != 'Breathe']
    anims.pop('breathe', None)
    souffle = lambda lo, hi: {'from': 'avatar_souffle', 'map': [0, 2, lo, hi]}
    cherche('bob')['bind'] = dict(y=souffle(0, -2 * SOUFFLE_TETE))
    cc = cherche('char')['children']
    i = next(k for k, n in enumerate(cc) if n.get('group') == 'bob')

    def torse(nom, kids):
        return dict(group=nom, position=[416, 1248],
                    bind=dict(scaleX=souffle(1, 1 + 2 * SOUFFLE_X), scaleY=souffle(1, 1 + 2 * SOUFFLE_Y)),
                    children=[dict(group=nom + '_o', position=[-416, -1248], children=kids)])
    cc[:] = [torse('avatar_torse', cc[:i]), cc[i], torse('avatar_bras', cc[i + 1:])]
