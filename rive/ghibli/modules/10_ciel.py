"""Ciel et vent du feu de camp : nuages qui glissent, feuillage, cimes et feuilles qui volent."""
import json, math, os, random, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import quand_visible  # noqa: E402

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = json.load(open(os.path.join(ICI, 'ciel_boites.json')))
B, PIV = D['boites'], D['pivots']

T = 920                                   # 40 x 23 s : le cycle des rafales de Scene.ventA
NUAGES = dict(gros=1, gauche=1, milieu=2, droite=2, petit=3, mini=4)   # tours par boucle : les petits vont plus vite
BOUQUETS = dict(haut=0.3, bas=2.4, pendant=4.3)                        # dephasage de chacun
CIMES = dict(cime_g=0.9, cime_m=3.1)


def image(nom, box, **k):
    a, b, c, d = box
    return dict(image='ciel_' + nom, src=f'assets/ciel-{nom}.webp',
                position=[(a + c) / 2, (b + d) / 2], size=[c - a, d - b], **k)


def s(t):
    return f'{round(t * 60)}f'


def defile(nom, tours):
    """x du nuage : part du repos, sort a droite, revient par la gauche (saut hors champ)."""
    a, _, c, _ = B[nom]
    w, x0 = c - a, (a + c) / 2
    g, d = -w / 2 - 24, 832 + w / 2 + 24           # hors champ, parallaxe comprise
    tour = d - g
    v = tours * tour / T
    keys = [[0, x0]]
    for i in range(tours):
        t = (d - x0 + i * tour) / v
        keys += [[s(t), round(d, 1), 'linear'], [f'{round(t * 60) + 1}f', round(g, 1), 'hold']]
    keys.append([s(T), x0, 'linear'])
    return keys


def pointu(x0, y0, w, h, px, py, portee, ang, frisson, ph):
    """Bouquet : tourne autour de son attache (poids nul a l'attache) et fremit."""
    X, Y = f'({x0}+u*{w}-{px})', f'({y0}+v*{h}-{py})'
    poids = f'min(1,sqrt({X}^2+{Y}^2)/{portee})^1.3'
    return dict(expr=[f'x-({ang})*{Y}*{poids}+{frisson}*{poids}*(sin(p*tau*7+v*9+u*5+{ph})-sin(v*9+u*5+{ph}))',
                      f'y+({ang})*{X}*{poids}+{frisson * 0.8:.2f}*{poids}*(sin(p*tau*5+u*11+v*4+{ph})-sin(u*11+v*4+{ph}))'],
                step='6f')


def cime(y0, h, py, amp, ph, biais):
    """Cime de sapin : se penche, nulle a la ligne de coupe."""
    poids = f'max(0,min(1,({py}-({y0}+v*{h}))/{py - y0}))^1.6'
    return dict(expr=[f'x+{poids}*({biais}+{amp}*(sin(p*tau*2+{ph})-sin({ph})))', 'y'], step='6f')


def vent(fort):
    tr = {}
    for nom, ph in BOUQUETS.items():
        x0, y0, x1, y1 = B[nom]
        px, py = PIV[nom]
        portee = max(abs(x0 - px), abs(x1 - px), abs(y1 - py)) * 0.85
        if fort:   # rafale : pousse vers la droite et bat, ~1,8 s par balancement
            ang = f'0.035*sin(p*tau*1+{ph})^2+0.075*(sin(p*tau*3+{ph})-sin({ph}))'
        else:
            ang = f'0.010*(sin(p*tau*1+{ph})-sin({ph}))'
        tr[f'ciel_{nom}.mesh'] = pointu(x0, y0, x1 - x0, y1 - y0, px, py, round(portee), ang, 2.2 if fort else 0.25, ph)
    for nom, ph in CIMES.items():
        _, y0, _, y1 = B[nom]
        tr[f'ciel_{nom}.mesh'] = cime(y0, y1 - y0, PIV[nom][1], 2.4 if fort else 0.5, ph, 1.6 if fort else 0)
    return dict(duration='6s', loop=True, tracks=tr)


def envols():
    """Deux feuilles, seulement pendant des rafales (instants = celles de Scene.ventA)."""
    rd = random.Random(5)
    trajets = dict(                        # depart, arrivee, duree, retard
        a=((556, 448), (880, 690), 4.6, 0.0),
        b=((-30, 268), (868, 610), 6.4, 0.5))
    rafales = [(0, 4.6, 'ab'), (3, 15.9, 'a'), (5, 4.9, 'b'), (8, 4.5, 'ab'), (11, 15.8, 'b'),
               (13, 5.0, 'a'), (16, 4.7, 'ab'), (19, 16.0, 'b'), (22, 4.6, 'a'), (25, 5.1, 'ab'),
               (28, 15.7, 'b'), (31, 4.8, 'ab'), (34, 4.6, 'a'), (37, 16.0, 'ab')]
    tr, noeuds = {}, []
    for n, (dep, arr, dur, retard) in trajets.items():
        nom = f'ciel_feuille_{n}'
        k = {c: [[0, v]] for c, v in (('x', dep[0]), ('y', dep[1]), ('rotation', 0), ('opacity', 0))}
        for periode, instant, qui in rafales:
            if n not in qui:
                continue
            t0 = periode * 23 + instant + retard
            ph, haut = rd.uniform(0, 6.28), rd.uniform(20, 46)
            N = int(dur * 4)
            for i in range(N + 1):
                q = i / N
                x = dep[0] + (arr[0] - dep[0]) * q + 16 * math.sin(q * 11 + ph) - 16 * math.sin(ph)
                y = dep[1] + (arr[1] - dep[1]) * q ** 1.5 - haut * math.sin(math.pi * q) + 11 * math.sin(q * 15 + ph)
                o = max(0, min(1, q * 9, (1 - q) * 6))
                t = s(t0 + dur * q)
                saut = ['hold'] if i == 0 else ['linear']
                k['x'].append([t, round(x, 1), *saut])
                k['y'].append([t, round(y, 1), *saut])
                k['rotation'].append([t, round(q * 620 + 40 * math.sin(q * 13 + ph), 1), *saut])
                k['opacity'].append([t, round(o, 2), *saut])
        for c, keys in k.items():
            keys.append([s(T), keys[0][1], 'hold'])
            tr[f'{nom}.{c}'] = keys
        a, b_, c_, d = B['feuille']
        noeuds.append(dict(image=nom, src='assets/ciel-feuille.webp', position=list(dep),
                           size=[c_ - a, d - b_], opacity=0))
    return noeuds, tr


def applique(g):
    feuilles, tr = envols()
    for nom, tours in NUAGES.items():
        tr[f'ciel_{nom}.x'] = defile(nom, tours)
    fond = image('fond', [0, 0, 832, 640])
    nuages = [image(n, B[n]) for n in NUAGES]
    avant = image('avant', [0, 0, 832, 1248])
    souples = [image(n, B[n], mesh=[2, 4]) for n in CIMES] + [image(n, B[n], mesh=[5, 4]) for n in BOUQUETS]
    g['cherche']('a_fond')['children'] = [fond, *nuages, avant, *souples,
                                          dict(group='ciel_envols', bind=dict(opacity='vent'), children=feuilles)]
    g['anims']['ciel_nuages'] = dict(duration=f'{T}s', loop=True, tracks=tr)
    g['anims']['ciel_calme'] = vent(False)
    g['anims']['ciel_rafale'] = vent(True)
    quand_visible(g, 'CielNuages', 'bgFeu', 'ciel_nuages', tr)
    quand_visible(g, 'CielVent', 'bgFeu', dict(blend='vent', animations=dict(ciel_calme=0, ciel_rafale=1)), g['anims']['ciel_calme']['tracks'])
