"""Petits details : ce qui bouge a peine, dans chaque lieu et sur chaque tenue, par-dessus ce que les autres modules posent.

Chaque lieu a sa boucle `details_<lieu>`, qui ne tourne que quand il se voit et que `vivant` vaut 1 (0 : mouvement
reduit, tout ce qui est ajoute ici disparait). Rien d'autre n'attend l'app : les instants sont ceux de la boucle."""
import math
import os
import random
import re
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import degrade, groupe, halo, pivot, rect, val  # noqa: E402

RIG = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'rig')
TOUR = 48                                 # secondes : la boucle des details d'un lieu
f = lambda t: f'{round(t * 60)}f'
LOUPE = 1.05                              # le decor est affiche agrandi autour du centre : les positions d'ici sont celles de l'ecran
fx, fy = (lambda x: 416 + (x - 416) / LOUPE), (lambda y: 624 + (y - 624) / LOUPE)
fx_, fy_ = (lambda x: 416 + (x - 416) * LOUPE), (lambda y: 624 + (y - 624) * LOUPE)      # l'inverse
borne = lambda e: f'max(0,min(1,{e}))'


# ---------------------------------------------------------------- outils
def passages(tr, nom, evts, op=1, fondu=.5, tour=TOUR):
    """Un objet qui passe : `evts` = (instant, duree, trajet(q) -> dict de proprietes, nombre de pas)."""
    cles = {}
    vu = [[0, 0]]
    for t0, dur, trajet, n in evts:
        for i in range(n + 1):
            for prop, v in trajet(i / n).items():
                k = cles.setdefault(prop, [[0, round(v, 2)]])
                k.append([f(t0 + dur * i / n), round(v, 2), 'hold' if i == 0 else 'linear'])
        vu += [[f(t0), 0, 'hold'], [f(t0 + fondu), op, 'inOutSine'], [f(t0 + dur - fondu), op, 'linear'], [f(t0 + dur), 0, 'inOutSine']]
    for prop, k in cles.items():
        tr[f'{nom}.{prop}'] = k + [[f(tour), k[0][1], 'hold']]
    tr[f'{nom}.opacity'] = vu + [[f(tour), 0, 'linear']]


def etoile(nom, x, y, e, couleur='#EAF4FF'):
    k = e * .24
    return dict(path=nom, position=[x, y], opacity=0, fill=couleur,
                d=f'M0 {-e} L{k} {-k} L{e} 0 L{k} {k} L0 {e} L{-k} {k} L{-e} 0 L{-k} {-k} Z')


def moitie(piste):
    """La meme piste sur une boucle deux fois plus courte : les nombres de tours, entiers, sont divises par deux."""
    return dict(piste, expr=re.sub(r'(?<![\w.])p\*(tau\*)?(\d+)', lambda m: f'p*{m[1] or ""}{max(1, round(int(m[2]) / 2))}', piste['expr']))


def scintille(tr, nom, i, tours, haut=1, bas=.1):
    tr[f'{nom}.opacity'] = dict(expr=f'{bas}+{haut - bas:.2f}*max(0,sin(p*tau*{tours}+{i * 2.3:.1f}))^3', step='8f')
    tr[f'{nom}.scale'] = dict(expr=f'.7+.4*max(0,sin(p*tau*{tours}+{i * 2.3:.1f}))^3', step='8f')


def gouttes(tr, pre, places, seed):
    """Des gouttes qui descendent une vitre par a-coups, avec leur trainee. `places` = (x, haut, bas)."""
    rd = random.Random(seed)
    kids = []
    for i, (x, y0, y1) in enumerate(places):
        n = f'{pre}{i}'
        e = rd.uniform(.8, 1.2)
        kids.append(groupe(n, [
            dict(path=n + '_t', d='M-.4 -46 L.4 -46 L1.1 0 L-1.1 0 Z', fill=degrade(-46, 0, [0, '#DDEBF500'], [1, '#DDEBF540'])),
            dict(path=n + '_g', d='M0 -5 C1.6 -2 2.7 0 2.7 2 C2.7 4 1.5 5 0 5 C-1.5 5 -2.7 4 -2.7 2 C-2.7 0 -1.6 -2 0 -5 Z', fill='#BFD6E69A'),
            dict(ellipse=n + '_e', position=[-.8, 1.6], size=[1.4, 1.9], fill='#FFFFFFC8')], position=[x, y0], scale=e, opacity=0))
        t, evts = rd.uniform(0, 6), []
        while t < TOUR - 9:
            dur = rd.uniform(4.5, 7.5)
            arrets = sorted(rd.random() for _ in range(3))
            glisse = [rd.uniform(-2.5, 2.5) for _ in range(4)]

            def trajet(q, a=arrets, g=glisse):
                # quatre glissades, chacune part doucement et s'arrete net
                s = min(3, int(q * 4))
                u = q * 4 - s
                bornes = [0, *a, 1]
                h = bornes[s] + (bornes[s + 1] - bornes[s]) * max(0, (u - .45) / .55) ** 1.7
                return dict(y=y0 + (y1 - y0) * h, x=x + sum(g[:s]) + g[s] * max(0, (u - .45) / .55))
            evts.append((t, dur, trajet, 24))
            t += dur + rd.uniform(3, 9)
        passages(tr, n, evts, .95, .6)
    return kids


def papillon(tr, nom, x, y, e, couleurs, battement, vol, tour=TOUR):
    """Un papillon (ou une phalene) : deux ailes qui battent, un trajet donne par deux expressions."""
    clair, sombre, trait = couleurs
    aile = lambda s: dict(path=f'{nom}_{"g" if s < 0 else "d"}', d=f'M0 -1 C{s * 3} -9 {s * 12} -11 {s * 12} -5 C{s * 12} -1 {s * 6} 0 {s * 3} 1 C{s * 8} 1 {s * 9} 6 {s * 6} 8 C{s * 3} 9 {s * 1} 5 0 2 Z',
                          fill=dict(gradient=dict(type='radial', center=[0, 0], radius=13, stops=[[0, sombre], [.45, clair], [1, clair]])),
                          stroke=dict(color=trait, width=.9, join='round'))
    n = groupe(nom, [groupe(nom + '_a', [aile(-1), aile(1)]), dict(ellipse=nom + '_c', position=[0, 1], size=[1.8, 8], fill=trait)], position=[x, y], scale=e)
    tr[f'{nom}.x'], tr[f'{nom}.y'] = (dict(expr=q, step='6f') for q in vol[:2])
    tr[f'{nom}.rotation'] = dict(expr=vol[2], step='8f')
    # il bat par series, et plane entre deux
    tr[f'{nom}_a.scaleX'] = dict(expr=f'.62+.38*cos(p*tau*{battement})*{borne(f".55+1.2*sin(p*tau*{round(tour / 3.4)})")}', step='2f')
    return n


def souffle(g, tr, image, boites, amp, colonnes=6, rangs=5, tours=(3, 7)):
    """Fait respirer un coin d'une image peinte : une maille serree sur `boites` (en unites du plan), immobile ailleurs."""
    n = g['cherche'](image)
    assert 'mesh' not in n, image
    pw, ph = Image.open(os.path.join(RIG, n['src'])).size
    (cx, cy), (w, h) = n['position'], n['size']
    us, vs = {0, 1}, {0, 1}
    zones = []
    for x0, y0, x1, y1 in ((fx(a), fy(b), fx(c), fy(d)) for a, b, c, d in boites):
        a = [max(0, min(1, (q - cx) / w + .5)) for q in (x0, x1)]
        b = [max(0, min(1, (q - cy) / h + .5)) for q in (y0, y1)]
        us |= {round(a[0] + (a[1] - a[0]) * i / colonnes, 4) for i in range(colonnes + 1)}
        vs |= {round(b[0] + (b[1] - b[0]) * i / rangs, 4) for i in range(rangs + 1)}
        zones.append((*a, *b))
    us, vs = sorted(us), sorted(vs)
    nc = len(us)
    n['mesh'] = dict(vertices=[[round((u - .5) * pw, 2), round((v - .5) * ph, 2)] for v in vs for u in us],
                     triangles=[t for j in range(len(vs) - 1) for i in range(nc - 1) for q in [j * nc + i] for t in ([q, q + 1, q + nc], [q + 1, q + nc + 1, q + nc])])
    k = pw / w
    # 0 sur le bord de la zone, 1 au milieu ; le bas (l'attache) tient plus que le haut
    poids = '+'.join(f'{borne(f"sin(pi*{borne(f"(u-{a0:.4f})/{a1 - a0:.4f}")})*1.5")}*{borne(f"sin(pi*{borne(f"(v-{b0:.4f})/{b1 - b0:.4f}")}^1.3)*1.4")}' for a0, a1, b0, b1 in zones)
    tr[f'{image}.mesh'] = dict(expr=[f'x+{amp * k:.2f}*({poids})*(.7*sin(p*tau*{tours[0]}+u*9+v*4)+.4*sin(p*tau*{tours[1]}+u*17-v*7))',
                                     f'y+{amp * k * .45:.2f}*({poids})*sin(p*tau*{tours[0]}+u*13+v*6+1)'], step='12f')


# ---------------------------------------------------------------- les lieux
def feu(g, tr, pose):
    rd = random.Random(3)
    ciel = []
    for i, (x, y, e) in enumerate(((150, 84, 5), (212, 70, 4), (188, 148, 5.5), (246, 118, 4), (143, 196, 4), (232, 190, 5), (292, 92, 4.5), (300, 440, 4), (386, 470, 4.5), (486, 494, 4), (640, 440, 4))):
        ciel.append(etoile(f'det_feu_e{i}', x, y, e))
        scintille(tr, f'det_feu_e{i}', i, 9 + (i * 5) % 11)
    filante = lambda x0, y0, x1, y1: lambda q: dict(x=x0 + (x1 - x0) * q, y=y0 + (y1 - y0) * q, scaleX=.25 + .75 * math.sin(math.pi * min(1, q * 1.25)))
    ciel.append(groupe('det_feu_filante', [
        dict(path='det_feu_filante_t', d='M0 0 L120 -2.2 L120 2.2 Z', fill=dict(gradient=dict(type='linear', **{'from': [0, 0], 'to': [120, 0]}, stops=[[0, '#FFFFFF'], [.15, '#D8EBFFB0'], [1, '#A8CCFF00']]))),
        halo('det_feu_filante_h', 1, 0, 8, [0, '#FFFFFF'], [.35, '#DCEBFF80'], [1, '#A8CCFF00'])], position=[400, 60], rotation=-27, opacity=0))
    passages(tr, 'det_feu_filante', [(8, .9, filante(372, 74, 150, 187), 8), (33, .8, filante(300, 60, 120, 152), 8)], 1, .2)
    pose('a_fond', ciel, apres='ciel_fond')
    # des lucioles autour de la tente et sous les arbres : elles s'allument chacune a leur rythme
    lucioles = []
    for i, (x, y) in enumerate(((148, 600), (262, 566), (296, 640), (176, 668), (268, 720), (530, 610), (578, 660), (556, 724), (318, 560))):
        n = f'det_feu_l{i}'
        lucioles.append(groupe(n, [halo(n + '_h', 0, 0, 13, [0, '#E9FF9AB0'], [.3, '#C6F06A48'], [1, '#9AD84000']), dict(ellipse=n + '_c', size=[3.4, 3.4], fill='#F8FFD0')], position=[x, y], opacity=0))
        a, b, c = rd.uniform(16, 34), rd.uniform(12, 26), rd.randint(3, 5)
        tr[n + '.x'] = dict(expr=f'{x}+{a:.1f}*sin(p*tau*{c}+{i})+{a * .4:.1f}*sin(p*tau*{c * 2 + 3}+{i * 2})', step='10f')
        tr[n + '.y'] = dict(expr=f'{y}+{b:.1f}*sin(p*tau*{c + 1}+{i * 1.7:.1f})+{b * .3:.1f}*cos(p*tau*{c * 3 + 1})', step='10f')
        tr[n + '.opacity'] = dict(expr=f'max(0,sin(p*tau*{8 + i % 4 * 3}+{i * 1.9:.1f}))^2.2*{borne(f".4+1.4*sin(p*tau*{2 + i % 2}+{i})")}', step='6f')
    pose('a_feu', lucioles)


VITRES = ((270, 239, 332, 317), (343, 239, 404, 317), (428, 239, 491, 317), (501, 239, 565, 317), (270, 331, 332, 560), (343, 331, 404, 560),
          (428, 331, 457, 560), (457, 331, 465, 543), (465, 331, 491, 531), (501, 331, 514, 545), (514, 331, 565, 541))


def refuge(g, tr, pose):
    # des flocons restes peints dans le ciel : une touche de la couleur d'a cote
    pose('sc_refuge', [dict(ellipse=f'det_ref_touche{i}', position=[round(fx_(x), 1), round(fy_(y), 1)], size=[l, h], fill=dict(gradient=dict(
        type='radial', center=[0, 0], radius=l / 2, stops=[[0, c], [.6, c], [1, c + '00']])))
        for i, (x, y, l, h, c) in enumerate(((314.5, 312, 15, 15, '#246A87'), (377.5, 337.5, 9, 9, '#3B7D8D'), (441.7, 311.4, 11, 9, '#246A87')))], apres='bg_refuge')
    # la neige tombait sur les montants : le decoupage suit maintenant les vraies vitres
    next(n for n in g['cherche']('refuge_fenetre')['children'] if n.get('path') == 'refuge_vitres_clip')['d'] = ' '.join(f'M{a} {b} L{c} {b} L{c} {d} L{a} {d} Z' for a, b, c, d in VITRES)
    # un chalet au loin, sa fenetre et sa fumee ; la neige que le vent arrache aux cretes
    chalet = groupe('det_ref_chalet', [
        dict(path='det_ref_fumee', d='M0 0 C-3 -7 3 -12 0 -19 C-3 -26 4 -31 2 -40', position=[4, -11], stroke=dict(color='#F2F4F6A0', width=3, cap='round'), opacity=.6),
        dict(path='det_ref_murs', d='M-10 8 L-10 -2 L10 -2 L10 8 Z', fill=degrade(-2, 8, [0, '#2E2830'], [1, '#54423E'])),
        dict(path='det_ref_cheminee', d='M3 -8 L3 -13 L6 -13 L6 -8 Z', fill='#3B3034'),
        dict(path='det_ref_toit', d='M-13 0 C-12 -4 -10 -8 -8 -9.5 C-3 -10.6 4 -10.4 8 -9.4 C10 -8 12 -4 13 0 C9 1.4 5 .2 1 1 C-4 1.8 -9 .4 -13 0 Z', fill=degrade(-10, 1, [0, '#E6E1D4'], [1, '#A9B9C4'])),
        dict(path='det_ref_congere', d='M-14 9 C-10 5 -6 7 -2 7 C4 7 9 4 14 9 Z', fill='#CDD3CC'),
        halo('det_ref_lueur', -3, 4, 13, [0, '#FFD07AB0'], [.4, '#FFB04A48'], [1, '#FF9A3000']),
        rect('det_ref_vitre', -6, 2, -1, 5.6, '#FFD98A')], position=[531, 498], scale=.8)
    tr['det_ref_lueur.opacity'] = dict(expr='.7+.16*sin(p*tau*13)+.12*sin(p*tau*31+1)', step='8f')
    tr['det_ref_fumee.rotation'] = dict(expr='6+7*sin(p*tau*6)', step='10f')
    tr['det_ref_fumee.scaleX'] = dict(expr='cos(p*tau*9)', step='8f')
    tr['det_ref_fumee.opacity'] = dict(expr='.5+.25*sin(p*tau*7+2)', step='10f')
    # quelqu'un eteint, puis rallume
    tr['det_ref_vitre.opacity'] = [[0, 1], ['1740f', 1, 'hold'], ['1743f', .1, 'linear'], ['2280f', .1, 'hold'], ['2283f', 1, 'linear'], [f(TOUR), 1, 'hold']]
    neige = []
    for i, (x, y, e, r) in enumerate(((440, 363, 1, 0), (313, 388, .8, 3), (538, 360, .8, -12))):
        n = f'det_ref_panache{i}'
        neige.append(dict(path=n, position=[x, y], rotation=r, opacity=0,
                          d=f'M-1 1 C{9 * e:.1f} {-5 * e:.1f} {26 * e:.1f} {-9 * e:.1f} {52 * e:.1f} {-8 * e:.1f} C{38 * e:.1f} {-3 * e:.1f} {20 * e:.1f} {1 * e:.1f} {2 * e:.1f} {4 * e:.1f} Z',
                          fill=dict(gradient=dict(type='linear', **{'from': [0, 0], 'to': [54 * e, 0]}, stops=[[0, '#FFFFFFD8'], [.4, '#F4F8FF88'], [1, '#E6F0FF00']]))))
        q = f'mod(p*{7 + i}+{i * .31:.2f},1)'
        tr[n + '.scaleX'] = dict(expr=f'.35+.95*{q}^.6', step='8f')
        tr[n + '.scaleY'] = dict(expr=f'.8+.5*{q}', step='8f')
        tr[n + '.opacity'] = dict(expr=f'.85*sin(pi*{q}^.6)^1.6', step='8f')
    pose('refuge_fenetre', [chalet, *neige], apres='refuge_crepuscule')
    # la cheminee rougit la couverture
    chaud = [halo('det_ref_plaid', 236, 800, 130, [0, '#FF9A4A52'], [.5, '#FF7A2E22'], [1, '#FF601400']),
             halo('det_ref_rebord', 610, 590, 120, [0, '#FF9A4A3A'], [.6, '#FF7A2E12'], [1, '#FF601400'])]
    for n, d in (('det_ref_plaid', 0), ('det_ref_rebord', 1.1)):
        tr[n + '.opacity'] = dict(expr=f'.62+.2*sin(p*tau*17+{d})+.12*sin(p*tau*41+{d * 2})+.08*sin(p*tau*67)', step='5f')
    pose('sc_refuge', chaud, avant='refuge_poussieres')


def salon(g, tr, pose):
    X, Y = lambda x: round((fx(x) - 97.02) / .77, 1), lambda y: round((fy(y) - 164.78) / .77, 1)      # `salon_piece` est reduit
    ciel = []
    for i, (x, y) in enumerate(((348, 326), (392, 316), (436, 336), (470, 318), (364, 372), (478, 372), (352, 430), (322, 352), (520, 336))):
        ciel.append(etoile(f'det_sal_e{i}', X(x), Y(y), 5.5 - i % 3))
        scintille(tr, f'det_sal_e{i}', i, 7 + (i * 5) % 9)
    avion = groupe('det_sal_avion', [
        dict(path='det_sal_avion_c', d='M-9 0 C-4 -2 6 -2 10 0 C6 1.6 -4 1.6 -9 0 Z M-1 0 L-6 5 L-3 5 L4 .5 Z M-8 0 L-11 -4 L-9 -4 L-5 0 Z', fill='#0E1D3C'),
        halo('det_sal_avion_r', -2, 2, 8, [0, '#FF6A5A'], [.3, '#FF4A3AA0'], [1, '#FF2A1A00']),
        halo('det_sal_avion_b', 10, 0, 6, [0, '#FFFFFF'], [.3, '#DCEBFF90'], [1, '#BBD6FF00'])], position=[X(300), Y(400)], rotation=-9, opacity=0)
    passages(tr, 'det_sal_avion', [(5, 17, lambda q: dict(x=X(300) + (X(540) - X(300)) * q, y=Y(396) + (Y(330) - Y(396)) * q), 6)], 1, .3)
    tr['det_sal_avion_r.opacity'] = dict(expr='max(0,sin(p*tau*40))^4', step='4f')
    tr['det_sal_avion_b.opacity'] = dict(expr='.25+.75*max(0,sin(p*tau*40+2.6))^10', step='4f')
    pose('salon_piece', [*ciel, avion], apres='salon_ciel')
    # une phalene autour de l'abat-jour, et la poussiere dans sa lumiere : elles partent quand la lampe s'eteint
    x, y = X(172), Y(560)
    lampe = [papillon(tr, 'det_sal_phalene', x, y, .95, ('#E9D9B4', '#B99A6A', '#4A3826'), 480,
                      (f'{x}+62*sin(p*tau*7)+20*sin(p*tau*19+1)', f'{y}+44*sin(p*tau*9+.6)+16*sin(p*tau*23)', '24*sin(p*tau*7+1.4)'))]
    rd = random.Random(9)
    for i in range(8):
        n, px, py = f'det_sal_p{i}', X(rd.uniform(140, 268)), Y(rd.uniform(500, 720))
        lampe.append(dict(ellipse=n, position=[px, py], size=[3.2, 3.2], fill='#FFE7B4', opacity=0))
        poussiere(tr, n, px, py, i, rd)
    pose('salon_piece', [groupe('det_sal_lampe', lampe, opacity=0, bind=dict(opacity='salonLampe'))])


def poussiere(tr, n, x, y, i, rd):
    a, b = rd.uniform(14, 30), rd.uniform(18, 40)
    tr[n + '.x'] = dict(expr=f'{x}+{a:.1f}*sin(p*tau*{2 + i % 3}+{i * 1.1:.1f})', step='12f')
    tr[n + '.y'] = dict(expr=f'{y}+{b:.1f}*sin(p*tau*{1 + i % 3}+{i * 1.9:.1f})', step='12f')
    tr[n + '.opacity'] = dict(expr=f'.62*max(0,sin(p*tau*{4 + i % 4}+{i * .8:.1f}))^1.6', step='12f')


def train(g, tr, pose):
    # des oiseaux qui tiennent l'allure du train, et la lumiere hachee par les arbres qui court sur la banquette
    oiseaux = []
    for i, (dx, dy, e) in enumerate(((0, 0, 1), (30, -13, .9), (34, 14, .88), (62, -25, .8), (69, 27, .78))):
        n = f'det_tr_o{i}'
        aile = lambda s: dict(path=f'{n}_{"g" if s < 0 else "d"}', d=f'M0 0 C{s * 4} -7 {s * 10} -8 {s * 17} -3 C{s * 11} -4 {s * 5} -2 0 3 Z', fill='#3C5560')
        oiseaux.append(groupe(n, [groupe(n + '_a', [aile(-1), aile(1)]), dict(ellipse=n + '_c', position=[-1, 1], size=[9, 3.4], fill='#3C5560')], position=[dx, dy], scale=e))
        tr[n + '_a.scaleY'] = dict(expr=f'.35+.85*sin(p*tau*{96 + i * 5}+{i * 1.3})*{borne(f".5+1.3*sin(p*tau*{9 + i}+{i})")}', step='3f')
        tr[n + '.y'] = dict(expr=f'{dy}+4*sin(p*tau*{11 + i}+{i * 1.7:.1f})', step='10f')
        tr[n + '.x'] = dict(expr=f'{dx}+5*sin(p*tau*{7 + i}+{i})', step='10f')
    vol = lambda q: dict(x=640 - 560 * (q + .10 * math.sin(q * math.tau)), y=372 - 70 * math.sin(math.pi * q) + 12 * math.sin(q * 14))
    pose('train_dehors', [groupe('det_tr_vol', oiseaux, position=[640, 372], opacity=0)], avant='train_mer')
    passages(tr, 'det_tr_vol', [(4, 26, vol, 40)], .9, .4)
    clip = 'M0 745 L832 745 L832 1248 L0 1248 Z M100 120 L206 120 L206 745 L100 745 Z M604 120 L740 120 L740 745 L604 745 Z'
    voile = dict(gradient=dict(type='linear', **{'from': [-75, 0], 'to': [75, 0]}, stops=[[0, '#FFF1C400'], [.35, '#FFF1C438'], [.65, '#FFF1C438'], [1, '#FFF1C400']]))
    bandes = groupe('det_tr_bandes', [dict(rect=f'det_tr_bande{i}', position=[x, 0], size=[150 * k, 1300], scaleX=k, fill=voile) for i, (x, k) in enumerate(((0, 1), (210, .6)))],
                    position=[-300, 700], rotation=14, opacity=0)
    passe = lambda q: dict(x=1150 - 1500 * q)
    passages(tr, 'det_tr_bandes', [(t, 2.2, passe, 1) for t in (2.5, 11, 14.2, 24, 31.5, 34, 43)], 1, .3)
    pose('sc_train', [dict(group='det_tr_lumiere', clip='det_tr_clip', bind=dict(opacity='trainJour'), children=[dict(path='det_tr_clip', d=clip, fill='#00000000'), bandes])], avant='train_poussieres')


def bibliotheque(g, tr, pose):
    g['cherche']('library_dehors_1')['src'] = 'assets/library-dehors-fondu.webp'      # fondus.py : plus de coupure dans le ciel
    pose('sc_library', gouttes(tr, 'det_bib_g', ((326, 150, 520), (372, 240, 600), (436, 120, 480), (482, 210, 530), (512, 330, 640), (396, 390, 560)), 4), avant='library_nuit_6')
    rd = random.Random(12)
    kids = []
    for i in range(10):
        n, x, y = f'det_bib_p{i}', rd.uniform(560, 700), rd.uniform(440, 745)
        kids.append(dict(ellipse=n, position=[round(x, 1), round(y, 1)], size=[2.8, 2.8], fill='#FFE7B4', opacity=0))
        poussiere(tr, n, round(x, 1), round(y, 1), i, rd)
    pose('sc_library', [groupe('det_bib_poussiere', kids, opacity=0, bind=dict(opacity='biblioHalo'))])
    # une souris, derriere les livres : elle passe la tete, regarde, et disparait
    poil, ombre, trait = '#6E6257', '#463D36', '#14100D'
    oreille = lambda s: [dict(ellipse=f'det_bib_o{s}', position=[s * 6.4, -7.5], size=[8.4, 8.8], fill=ombre, stroke=dict(color=trait, width=1.1)),
                         dict(ellipse=f'det_bib_r{s}', position=[s * 6.2, -7], size=[4.6, 5], fill='#9A6F68')]
    tete = groupe('det_bib_souris', [
        *oreille(-1), *oreille(1),
        dict(path='det_bib_tete', d='M-8 8 C-10 0 -6 -7 0 -7 C6 -7 10 0 8 8 C5 11 -5 11 -8 8 Z', fill=poil, stroke=dict(color=trait, width=1.1)),
        groupe('det_bib_yeux', [q for s in (-1, 1) for q in (dict(ellipse=f'det_bib_y{s}', position=[s * 3.5, -.6], size=[2.8, 3.2], fill='#0D0A08'), dict(ellipse=f'det_bib_l{s}', position=[s * 3.5 + .5, -1.4], size=[1, 1], fill='#FFE9C0'))]),
        dict(ellipse='det_bib_nez', position=[0, 4], size=[2.2, 1.6], fill='#C98A84')], position=[650, 380])
    pose('sc_library', [dict(group='det_bib_etagere', clip='det_bib_c', children=[dict(path='det_bib_c', d='M600 341 L691 341 L691 362 L672 364 L622 364 L600 359 Z', fill='#00000000'), tete])], avant='bib_vitre')
    haut, bas = 356, 380
    cles = [[0, bas]]
    for t, ferme in ((10, 6), (31, 3.2)):
        cles += [[f(t), bas, 'hold'], [f(t + .5), haut + 6, 'outSine'], [f(t + 1.5), haut + 6, 'linear'], [f(t + 1.8), haut, 'outSine'], [f(t + ferme), haut, 'linear'], [f(t + ferme + .22), bas, 'inSine']]
    tr['det_bib_souris.y'] = cles + [[f(TOUR), bas, 'hold']]
    tr['det_bib_souris.x'] = [[0, 634], [f(24), 634, 'hold'], ['1441f', 664, 'hold'], [f(TOUR), 634, 'hold']]
    tr['det_bib_souris.rotation'] = dict(expr='9*sin(p*tau*19)*max(0,sin(p*tau*11+1))', step='6f')
    tr['det_bib_yeux.scaleY'] = dict(expr='1-.92*max(0,sin(p*tau*22+.5))^60', step='2f')


def cafe(g, tr, pose, lent):
    for n in _tous(g['cherche']('cafe_nuages_bg')['children']):
        if 'src' in n:
            n['src'] = 'assets/cafe-nuages-bas.webp'      # fondus.py
    # en face, quelqu'un passe derriere sa fenetre, puis l'etage du dessus s'eteint et se rallume
    haut = dict(path='det_caf_eteint', d='M496 344.6 H506.8 V366.3 H496 Z M509.4 344.6 H519.5 V366.3 H509.4 Z M496 369.6 H506.8 V395.9 H496 Z '
                'M509.4 369.6 H517.8 L513 379.6 L516.4 395 L509.4 395.9 Z', fill='#36465AF2', opacity=0)
    tr['det_caf_eteint.opacity'] = [[0, 0], [f(19), 0, 'hold'], [f(19.08), 1, 'linear'], [f(36), 1, 'hold'], [f(36.08), 0, 'linear'], [f(TOUR), 0, 'hold']]
    ombre = dict(group='det_caf_fenetre', clip='det_caf_c', children=[
        dict(path='det_caf_c', d='M490 477 L518 478 L518 520 L490 519 Z', fill='#00000000'),
        dict(path='det_caf_ombre', d='M-8 26 C-9 10 -6 5 -3 3 C-6 -1 -5 -9 0 -9 C5 -9 6 -1 3 3 C7 5 9 10 8 26 Z', position=[476, 498], fill='#5A4A45B8')])
    k = [[0, 476], [f(6), 476, 'hold'], [f(8), 503, 'inOutSine'], [f(13), 503, 'linear'], [f(15), 532, 'inOutSine'], [f(28), 532, 'hold'], [f(31.5), 476, 'inOutSine'], [f(TOUR), 476, 'hold']]
    tr['det_caf_ombre.x'] = k
    pose('sc_cafe', [haut, ombre], avant='cafe_pluie_a')
    # les gouttes font des ronds sur les paves mouilles
    ronds = []
    for i, (x, y) in enumerate(((286, 742), (318, 724), (292, 702), (330, 742), (306, 682), (278, 720), (326, 700))):
        n, e = f'det_caf_rond{i}', .55 + (y - 670) / 110
        ronds.append(dict(ellipse=n, position=[x, y], size=[round(22 * e, 1), round(7.5 * e, 1)], stroke=dict(color='#DDEBF4', width=1.3), opacity=0))
        q = f'mod(p*{27 + i * 2}+{i * .37:.2f},1)'
        tr[n + '.scale'] = dict(expr=f'.15+.95*{borne(f"{q}*2.2")}^.6', step='3f')
        tr[n + '.opacity'] = dict(expr=f'.8*{borne(f"1-{q}*2.2")}', step='3f')
    pose('sc_cafe', ronds, avant='cafe_pluie_b')
    pose('sc_cafe', gouttes(tr, 'det_caf_g', ((290, 330, 640), (338, 200, 280), (356, 325, 560), (386, 330, 520), (440, 190, 280), (462, 325, 540), (512, 330, 620), (540, 325, 560)), 7), avant='cafe_salle_33')
    # le chat dort, mais une oreille reste de garde
    chat = next(n for n in g['cherche']('cafe_chat')['children'][0]['children'] if 'image' in n)
    chat['mesh'] = [8, 6]
    (cx, cy), (w, h) = chat['position'], chat['size']
    u, v = (fx(152) - cx) / w + .5, (fy(463) - cy) / h + .5
    pw = Image.open(os.path.join(RIG, chat['src'])).size[0]
    p = f'exp(-(((u-{u:.3f})*{w:.0f}/13)^2+((v-{v:.3f})*{h:.0f}/12)^2))'
    tic = '(max(0,sin(p*tau+.4))^300*sin(p*tau*34))'
    lent[chat['image'] + '.mesh'] = dict(expr=[f'x-{5 * pw / w:.2f}*{p}*{tic}', f'y+{3.4 * pw / w:.2f}*{p}*{tic}'], step='4f')


def plage(g, tr, pose, lent):
    # un voilier au large, les pins et la toile du parasol dans la brise
    voilier = dict(image='det_pla_voilier', src='assets/train-voilier.webp', position=[0, -15], size=[30, 31])
    pose('sc_beach', [dict(group='det_pla_large', clip='det_pla_clip', children=[
        rect('det_pla_clip', 366, 600, 900, 698, '#00000000'),
        groupe('det_pla_bateau', [groupe('det_pla_tangage', [voilier])], position=[640, 697])])], avant='plage_mer_surface')
    tr['det_pla_bateau.x'] = [[0, 640], [f(TOUR / 2), 548, 'inOutSine'], [f(TOUR), 640, 'inOutSine']]
    tr['det_pla_bateau.scaleX'] = [[0, 1], [f(TOUR / 2 - 1), 1, 'hold'], [f(TOUR / 2 + 1), -1, 'inOutSine'], [f(TOUR - 1), -1, 'hold'], [f(TOUR), 1, 'inOutSine']]
    tr['det_pla_tangage.rotation'] = dict(expr='3.2*sin(p*tau*11)+1.3*sin(p*tau*17+1)', step='8f')
    tr['det_pla_tangage.y'] = dict(expr='.9*sin(p*tau*14)', step='8f')
    souffle(g, lent, 'beach_sol_13', ((90, 385, 250, 560),), 3.4)
    toile = g['cherche']('plage_parasol')['children'][0]
    toile['mesh'] = [6, 4]
    pw = Image.open(os.path.join(RIG, toile['src'])).size[0] / toile['size'][0]
    lent[toile['image'] + '.mesh'] = dict(expr=['x', f'y+{2.6 * pw:.2f}*u^1.4*(.7*sin(p*tau*5-u*6)+.4*sin(p*tau*12-u*11+v*3))'], step='8f')


def foret(g, tr, pose, lent):
    pose('sc_forestCabin', [papillon(tr, 'det_for_pap', 230, 640, 1.15, ('#F8E7A6', '#E9A54E', '#4B3420'), 336,
                                     ('236+92*sin(p*tau*3+1)+26*sin(p*tau*10)+8*sin(p*tau*29)', '610+78*sin(p*tau*4)+20*sin(p*tau*13+1)+7*sin(p*tau*31)', '20*sin(p*tau*3+2.4)+10*sin(p*tau*10)')),
                            papillon(tr, 'det_for_pap2', 560, 640, .8, ('#EAF3F5', '#A8C7D6', '#3A4A50'), 384,
                                     ('585+46*sin(p*tau*4)+18*sin(p*tau*11+2)', '610+64*sin(p*tau*3+2)+16*sin(p*tau*14)', '18*sin(p*tau*4+1)'))], avant='foret_rayon_a')
    souffle(g, lent, 'forestCabin_sol_5', ((300, 240, 640, 560),), 3.6, 7, 6)
    souffle(g, lent, 'forestCabin_branche_10', ((60, 40, 460, 330),), 3.8, 7, 5, (3, 8))


def vaisseau(g, tr, pose):
    # une aurore au ras de l'horizon, des orages muets dans les nuages, une loupiote sur le boitier
    rayons = []
    for i in range(12):
        x = 196 + i * 37
        n, y, haut = f'det_vai_aurore{i}', 1950 - math.sqrt(1488 ** 2 - (x - 545) ** 2), 1.5 + .7 * math.sin(i * 2.1)
        c = ('#5CF0B4', '#58E6C8', '#74D0F4')[i % 3]
        rayons.append(halo(n, x, round(y + 8, 1), 46, [0, c + 'D8'], [.35, c + '7C'], [.7, c + '24'], [1, c + '00'], scaleX=.62, scaleY=haut, opacity=0))
        # une vague de lumiere court d'un bout a l'autre du rideau
        tr[n + '.opacity'] = dict(expr=f'.8*max(0,sin(p*tau*3-{i * .33:.2f}))^1.4*(.7+.3*sin(p*tau*13+{i * 1.7:.1f}))', step='12f')
        tr[n + '.scaleY'] = dict(expr=f'{haut:.2f}*(1+.22*sin(p*tau*9-{i * .8:.1f}))', step='12f')
    pose('vaisseau_dehors', rayons, avant='vaisseau_air')
    for k in (0, 1):
        n = g['cherche'](f'vaisseau_nuages_{k}')
        images = [c for c in n['children'] if 'image' in c]
        for i, im in enumerate(images):
            e = f'det_vai_orage{k}_{i}'
            w = im['size'][0]
            n['children'].append(halo(e, im['position'][0] - w * .12, im['position'][1] + 2, w * .3, [0, '#E8F0FFD0'], [.35, '#A9C4FF70'], [1, '#86A8FF00'], scaleY=.42, opacity=0))
            cles = [[0, 0]]
            for t in (3 + i * 3.3, 17 + i * 5.1, 34 + i * 2.7):
                cles += [[f(t), 0, 'hold'], [f(t + .1), .8, 'linear'], [f(t + .3), .25, 'linear'], [f(t + .42), .6, 'linear'], [f(t + 1), 0, 'outSine']]
            tr[e + '.opacity'] = cles + [[f(TOUR), 0, 'hold']]
    pose('sc_deepSpace', [halo('det_vai_led', 713, 388, 9, [0, '#C8FFD8'], [.3, '#58E890A0'], [1, '#30C06000'])])
    tr['det_vai_led.opacity'] = dict(expr='max(0,sin(p*tau*24))^3', step='6f')


def serre(g, tr, pose, lent):
    # la lampe a petrole vit, une phalene tourne autour de l'ampoule, les palmes respirent
    flamme = [halo('det_ser_lueur', 163, 768, 74, [0, '#FFD98A80'], [.35, '#FFB04E38'], [1, '#FF8A2000']),
              dict(path='det_ser_flamme', position=[163.5, 780], d='M0 0 C-5 -3 -5 -10 0 -21 C5 -10 5 -3 0 0 Z', blend='screen', fill=degrade(-21, 0, [0, '#FFF3C8'], [.6, '#FFCF6A'], [1, '#FF9A3A']), opacity=.8)]
    tr['det_ser_lueur.opacity'] = dict(expr='.6+.2*sin(p*tau*37)+.12*sin(p*tau*83+1)+.08*sin(p*tau*131)', step='5f')
    tr['det_ser_flamme.scaleY'] = dict(expr='.92+.16*sin(p*tau*61)+.1*sin(p*tau*113+1)', step='4f')
    tr['det_ser_flamme.rotation'] = dict(expr='4*sin(p*tau*43)+3*sin(p*tau*97)', step='4f')
    pose('sc_greenhouse', [*flamme, papillon(tr, 'det_ser_phalene', 630, 390, .85, ('#F1E6C8', '#C0A878', '#4F4430'), 480,
                                             ('628+48*sin(p*tau*8)+16*sin(p*tau*21+1)', '392+38*sin(p*tau*11+.6)+14*sin(p*tau*25)', '24*sin(p*tau*8+1.4)'))])
    souffle(g, lent, 'greenhouse_serre_8', ((520, 370, 780, 700),), 3.2, 6, 6)


# ---------------------------------------------------------------- les tenues
EMBLEME = ('M530.4 964.2 L517 945 L497.8 927.7 L478 916.2 L470.3 914.3 L472.2 923.2 L471.6 930.9 L467.7 938.6 L462 944.4 L454.9 948.2 L444 948.8 L442.1 945 L435.7 909.8 L434.4 909.2 '
           'L428.7 924.5 L416.5 924.5 L411.4 911.7 L409.5 910.4 L403.7 945.6 L399.2 948.8 L385.2 947.6 L374.9 939.2 L370.4 928.4 L372.4 914.9 L369.2 914.9 L357 920.7 L335.2 936.7 L323.1 949.5 '
           'L312.2 964.8 L307.1 975.7 L304.5 986 L323.7 979.6 L334.6 979.6 L341 981.5 L352.5 988.5 L360.2 996.8 L366.6 1007.1 L378.8 994.9 L383.9 993 L393.5 993.6 L405 1002 L422.9 1030.1 '
           'L440.2 1001.3 L451.7 993 L460 992.4 L468.4 996.2 L477.3 1005.8 L489.5 989.8 L505.5 980.2 L520.2 978.9 L530.4 981.5 L538.1 984.7 Z')


def tenues(g):
    cherche, anims, vm, num, HX, HY = g['cherche'], g['anims'], g['vm'], g['num'], g['HX'], g['HY']
    vm['lunettes_reflet'] = num(-1)

    def suit_la_tete(nom, z):
        anims['turn']['tracks'][nom + '.x'] = dict(expr=f'{z}*sin({g["a"]})')
        anims['turn']['tracks'][nom + '.scaleX'] = dict(expr=f'cos({g["a"]})')
        anims['nod']['tracks'][nom + '.y'] = dict(expr=f'{z}*sin({g["b"]})')
    # ---- un reflet qui glisse sur les verres
    y, r, k = HY(1072), 21, .5523
    verres = []
    for i, x in enumerate((HX(800), HX(2 * g['CX'] - 800))):
        n = f'det_verre{i}'
        c = k * r
        rond = f'M{x - r:.2f} {y:.2f} C{x - r:.2f} {y - c:.2f} {x - c:.2f} {y - r:.2f} {x:.2f} {y - r:.2f} C{x + c:.2f} {y - r:.2f} {x + r:.2f} {y - c:.2f} {x + r:.2f} {y:.2f} ' \
               f'C{x + r:.2f} {y + c:.2f} {x + c:.2f} {y + r:.2f} {x:.2f} {y + r:.2f} C{x - c:.2f} {y + r:.2f} {x - r:.2f} {y + c:.2f} {x - r:.2f} {y:.2f} Z'
        verres.append(dict(group=n, clip=n + '_c', children=[
            dict(path=n + '_c', d=rond, fill='#00000000'),
            groupe(n + '_r', [dict(rect=n + '_l', size=[13, 70], rotation=24, fill='#FFFFFF6E'), dict(rect=n + '_f', position=[13, 0], size=[4, 70], rotation=24, fill='#FFFFFF50')],
                   position=[x, round(y, 2)], bind=dict(x=val('lunettes_reflet', x - 46, x + 40, -1, 1)))]))
    lunettes = cherche('s_lunettes')['children'][0]['children']
    lunettes.append(groupe('det_verres_t', verres))
    suit_la_tete('det_verres_t', 76)
    # ---- Batman : la lumiere passe sur l'embleme (meme nombre que le reflet de RoboCop)
    batman = cherche('bat_corps')
    porteur = next(n for n in _tous(g['nodes']) if any(c is batman for c in n.get('children', [])))
    porteur['children'].append(dict(group='det_embleme', clip='det_embleme_c', children=[
        dict(path='det_embleme_c', d=EMBLEME, fill='#00000000'),
        groupe('det_embleme_r', [dict(rect='det_embleme_l', size=[90, 260], rotation=22, blend='screen',
                                      fill=dict(gradient=dict(type='linear', **{'from': [-45, 0], 'to': [45, 0]}, stops=[[0, '#A9BBDD00'], [.5, '#A9BBDD5C'], [1, '#A9BBDD00']])))],
               position=[180, 968], bind=dict(x=val('tenue_reflet', 200, 640, -1, 1)))]))
    # ---- RoboCop : le voyant rougit le nez et les joues en passant
    visiere = cherche('robo_visiere')
    vy = cherche('robo_voyant')['position'][1]
    visiere['children'].append(groupe('det_joues_t', [dict(ellipse='det_joues', position=[0, vy + 36], size=[78, 44], blend='screen', bind=dict(x=val('tenue_balayage', -30, 30, -1, 1), opacity='tenue_voyant'),
                                                          fill=dict(gradient=dict(type='radial', center=[0, 0], radius=39, stops=[[0, '#FF2A1AB0'], [.5, '#FF2A1A50'], [1, '#FF2A1A00']])))]))
    suit_la_tete('det_joues_t', 70)
    # ---- la Singularite : elle s'effrite en poussiere d'etoiles, qui monte des epaules en tournant
    rd = random.Random(17)
    bords = [q for p in g['LT']['hoodie']['sil'] for q in p]
    y0 = min(q[1] for q in bords)
    epaules = [q for q in bords if q[1] < y0 + 270 and abs(q[0] - 422) > 90]
    tr, grains = {}, []
    for i in range(16):
        x, y_ = rd.choice(epaules)
        n, cote, e = f'det_grain{i}', 1 if x > 422 else -1, rd.uniform(2.2, 4.6)
        grains.append(etoile(n, x, y_, e, rd.choice(('#FFD6FA', '#D9B8FF', '#FFFFFF'))) if i % 2 else dict(ellipse=n, position=[x, y_], size=[e * .8, e * .8], opacity=0, fill='#FFB4F6'))
        q, loin, haut, w = f'mod(p*{rd.choice((2, 2, 3))}+{rd.random():.3f},1)', rd.uniform(18, 52), rd.uniform(70, 150), rd.uniform(8, 18)
        tr[n + '.x'] = dict(expr=f'{x:.1f}+{cote * loin:.1f}*{q}+{w:.1f}*sin({q}*tau*1.6+{i})*{q}', step='6f')
        tr[n + '.y'] = dict(expr=f'{y_:.1f}-{haut:.1f}*{q}^1.3+{w * .5:.1f}*cos({q}*tau*1.6+{i})*{q}', step='6f')
        tr[n + '.opacity'] = dict(expr=f'min(1,{q}*7)*(1-{q})^1.2', step='6f')
    corps = cherche('halo_hoodie')
    porteur = next(n for n in _tous(g['nodes']) if any(c is corps for c in n.get('children', [])))
    porteur['children'].append(groupe('det_grains', grains, position=corps.get('position', [0, 0]), bind=dict(opacity='vivant')))
    boucle(g, 'details_singularite', 'tenue_espace', tr, 12)


def _tous(ns):
    for n in ns:
        yield n
        yield from _tous(n.get('children', []))


def boucle(g, nom, fond, tr, duree=TOUR):
    premiere, piste = next(iter(tr.items()))
    g['anims'][nom] = dict(duration=f'{duree}s', loop=True, tracks=tr)
    g['anims'][nom + '_off'] = dict(duration='1f', tracks={premiere: piste[:1] if isinstance(piste, list) else piste})
    g['couches'].append(dict(name=nom, entry='off', states=dict(off=nom + '_off', on=nom), transitions=[
        {'from': 'off', 'to': 'on', 'when': f'{fond} > 0 && vivant > 0'},
        {'from': 'on', 'to': 'off', 'when': f'{fond} == 0'}, {'from': 'on', 'to': 'off', 'when': 'vivant == 0'}]))


LIEUX = dict(campfire=('bgFeu', feu), mountainHut=('bgRefuge', refuge), livingRoom=('bgSalon', salon), trainCompartment=('bgTrain', train), library=('bgBiblio', bibliotheque),
             cafe=('bgCafe', cafe), beach=('bgPlage', plage), forestCabin=('bgForet', foret), deepSpace=('bgVaisseau', vaisseau), greenhouse=('bgSerre', serre))

SOUFFLES = {'cafe', 'beach', 'forestCabin', 'greenhouse'}


def applique(g):
    g['vm']['vivant'] = g['num'](1)
    noms = lambda n: [n.get(k) for k in ('group', 'image', 'path', 'ellipse', 'rect', 'solo')]
    compte = [0]

    def pose(parent, kids, apres=None, avant=None):
        """Glisse les details dans `parent`, sous un groupe que le mouvement reduit eteint."""
        ici = g['cherche'](parent)['children']
        i = len(ici)
        if apres or avant:
            i = next(j for j, n in enumerate(ici) if (apres or avant) in noms(n)) + (1 if apres else 0)
        compte[0] += 1
        place = {} if parent == 'salon_piece' else dict(position=[round(fx(0), 3), round(fy(0), 3)], scale=round(1 / LOUPE, 5))
        ici.insert(i, groupe(f'details_{compte[0]}', kids, bind=dict(opacity='vivant'), **place))
    for lieu, (fond, detail) in LIEUX.items():
        tr = {}
        lent = {}                         # les images deformees : une boucle courte, car chaque sommet y a ses cles
        detail(g, tr, pose, *([lent] if lieu in SOUFFLES else []))
        if lent:
            boucle(g, f'souffle_{lieu}', fond, lent, 16)
        # ce qui se repete sans cesse tient dans une demi-boucle : deux fois moins de cles
        rares = {k: v for k, v in tr.items() if isinstance(v, list)}
        sans_cesse = {k: moitie(v) for k, v in tr.items() if isinstance(v, dict)}
        if rares:
            boucle(g, f'details_{lieu}', fond, rares)
        boucle(g, f'frisson_{lieu}', fond, sans_cesse, TOUR // 2)
    tenues(g)
