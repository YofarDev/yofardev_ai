"""Atelier d'hydravion : l'avion rouge pend aux poutres et se balance, son helice tourne quand on le touche ; dehors la mer
doree, les nuages, des mouettes et parfois un autre hydravion ; dedans la poussiere et les reflets de l'eau au plafond."""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, degrade, groupe, halo, pivot, rect, val  # noqa: E402

K = .45                                  # taille de l'avion : son moyeu, (604, 380) dans l'image, est en (418, 285)
PORTE = 'M250 424 L579 424 L580 801 L250 801 Z'


def pt(x, y):
    return round(418 + (x - 604) * K, 2), round(285 + (y - 380) * K, 2)


def applique(g):
    D = Decor('workshop', 'bgAtelier')
    b = D.B
    tr = {}
    rd = random.Random(4)
    # ---- la mer : des eclats qui s'allument et une houle lente
    eclats = []
    for i in range(18):
        t = rd.random() ** 1.2
        x, y, w = rd.uniform(262, 566), 656 + 134 * t, 10 + 34 * t
        eclats.append(dict(path=f'atelier_eclat{i}', position=[x, y], opacity=0, fill='#FFFBE2',
                           d=f'M{-w / 2:.1f} 0 Q0 {-1.2 - 2.2 * t:.1f} {w / 2:.1f} 0 Q0 {1 + 1.4 * t:.1f} {-w / 2:.1f} 0 Z'))
        tr[f'atelier_eclat{i}.opacity'] = dict(expr=f'.95*sin(p*tau*{1 + i % 3}+{i * 2.4:.2f})^4', step='8f')
        tr[f'atelier_eclat{i}.x'] = dict(expr=f'{x:.1f}+{3 + 5 * t:.1f}*sin(p*tau+{i * 1.3:.2f})', step='12f')
    def nuages(k):
        out = []
        for nom, x, y, w, o in (('nuage-a', -20, 560, 170, .95), ('nuage-b', 170, 462, 120, .7), ('nuage-a', 330, 500, 130, .85), ('nuage-b', 450, 600, 130, .95)):
            q = b[nom]
            out.append(D.image(nom, (x, y - w * (q[3] - q[1]) / (q[2] - q[0]), x + w, y), opacity=o))
        return out
    # un tour de 560 : la porte n'en montre que 325, les copies ne se voient pas passer
    ciel_n = groupe('atelier_nuages', [groupe(f'atelier_nuages_{k}', nuages(k), position=[k * 560, 0]) for k in (0, 1)], bind=dict(x=val('atelierNuages', -560, 0)))
    trait = dict(color='#5A4634', width=1.6, join='round')
    vol = groupe('atelier_vol', [
        dict(path='atelier_vol_q', d='M-30 -4 L-40 -19 L-31 -19 L-19 -5 Z', fill='#B4453A', stroke=trait),
        dict(path='atelier_vol_c', d='M-36 -3 C-20 -10 8 -12 24 -7 C32 -4 32 3 24 5 C6 8 -18 5 -36 -1 Z', fill=degrade(-10, 7, [0, '#D8604E'], [1, '#93342F']), stroke=trait),
        dict(path='atelier_vol_v', d='M2 -10 C6 -16 13 -15 16 -9 Z', fill='#E9F2E6', stroke=trait),
        dict(path='atelier_vol_f', d='M-6 6 L-8 14 M10 5 L10 14 M-22 14 C-12 11 14 11 22 14 C16 20 -12 21 -22 14 Z', fill='#EFE2C4', stroke=trait),
        dict(path='atelier_vol_a', d='M-10 -3 L14 -4 L8 3 L-14 3 Z', fill='#C9523F', stroke=trait),
        dict(ellipse='atelier_vol_h', position=[31, -1], size=[4, 26], fill='#F6E3B0A0')],
        rotation=-5, scale=.85, bind=dict(x=val('atelierVol', 200, 630), y=val('atelierVol', 500, 446)))
    tr['atelier_vol_h.scaleY'] = dict(expr='.75+.25*sin(p*tau*60)', step='2f')
    mouettes = []
    for i, (x, y, e) in enumerate(((0, 0, 1), (34, 15, .8), (58, -8, .66))):
        aile = lambda s: dict(path=f'atelier_mouette{i}_{"g" if s < 0 else "d"}', d=f'M0 0 C{s * 6} -8 {s * 13} -8 {s * 20} -2', stroke=dict(color='#8A6A48', width=2.4, cap='round'))
        mouettes.append(groupe(f'atelier_mouette{i}', [groupe(f'atelier_mouette{i}_a', [aile(-1), aile(1)])], position=[x, y], scale=e))
        tr[f'atelier_mouette{i}_a.scaleY'] = dict(expr=f'.65+.45*sin(p*tau*{8 + i}+{i * 1.3})', step='3f')
    mouettes = groupe('atelier_mouettes', mouettes, bind=dict(x=val('atelierMouettes', 600, 150), y=val('atelierMouettes', 530, 446)))
    dehors = dict(group='atelier_dehors', clip='atelier_porte', children=[
        dict(path='atelier_porte', d=PORTE, fill='#00000000'),
        rect('atelier_ciel', 246, 420, 584, 652, degrade(-116, 116, [0, '#EFDFA8'], [.6, '#F4E6B8'], [1, '#FBEFC8'])),
        halo('atelier_soleil', 330, 600, 210, [0, '#FFFBE6D0'], [.3, '#FFF1BE70'], [1, '#FFE08A00'], bind=dict(opacity='atelierSoleil')),
        ciel_n, vol, mouettes, D.image('ile'), D.image('mer'),
        groupe('atelier_sillage', [halo('atelier_sillage_h', 0, 0, 100, [0, '#FFF9DCC0'], [.5, '#FFF3B850'], [1, '#FFEFA000'], scaleX=.5, scaleY=1.1)], position=[330, 690], bind=dict(opacity='atelierSoleil')),
        *eclats])
    # ---- la lumiere de la porte : un voile chaud sur le seuil, et les reflets de l'eau qui dansent sous le toit
    voile = groupe('atelier_voile', [halo('atelier_voile_h', 415, 620, 330, [0, '#FFE9A83C'], [.5, '#FFD88018'], [1, '#FFC86000']),
                                     dict(path='atelier_nappe', d='M254 800 L577 800 L700 832 L420 892 Z', fill=degrade(800, 892, [0, '#FFE9A848'], [1, '#FFD88000']), blend='screen')],
                   bind=dict(opacity='atelierSoleil'))
    eau = []
    for i in range(9):
        x, y = 200 + 54 * i, 330 + 26 * (i % 3) - 10 * (i % 2)
        w = 30 + 12 * (i % 4)
        eau.append(dict(path=f'atelier_eau{i}', position=[x, y], opacity=0, blend='screen', d=f'M{-w} 0 C{-w * .5:.0f} -9 {-w * .2:.0f} 5 0 -2 C{w * .3:.0f} -9 {w * .6:.0f} 4 {w} -1 C{w * .6:.0f} 9 {w * .3:.0f} -2 0 5 C{-w * .2:.0f} 11 {-w * .5:.0f} -2 {-w} 0 Z', fill='#FFDF9A'))
        tr[f'atelier_eau{i}.opacity'] = dict(expr=f'.17*sin(p*tau*{1 + i % 2}+{i * 1.9:.1f})^2', step='8f')
        tr[f'atelier_eau{i}.x'] = dict(expr=f'{x}+9*sin(p*tau+{i * 1.1:.1f})', step='12f')
        tr[f'atelier_eau{i}.scaleY'] = dict(expr=f'1+.5*sin(p*tau*2+{i * 2.1:.1f})', step='8f')
    poussiere = []
    for i in range(16):
        x, y = rd.uniform(170, 660), rd.uniform(440, 880)
        r = rd.uniform(1.1, 2.4)
        poussiere.append(dict(ellipse=f'atelier_grain{i}', position=[x, y], size=[2 * r, 2 * r], fill='#FFE9B4', opacity=0))
        a, e = rd.uniform(14, 34), rd.uniform(20, 46)
        tr[f'atelier_grain{i}.x'] = dict(expr=f'{x:.1f}+{a:.1f}*sin(p*tau+{i})', step='12f')
        tr[f'atelier_grain{i}.y'] = dict(expr=f'{y:.1f}+{e:.1f}*sin(p*tau+{i * 1.7:.1f})', step='12f')
        tr[f'atelier_grain{i}.opacity'] = dict(expr=f'.75*sin(p*tau*{1 + i % 2}+{i * .8:.1f})^2', step='12f')
    poussiere = groupe('atelier_poussiere', poussiere, opacity=.8, bind=dict(opacity='atelierPoussiere'))

    # ---- l'avion pendu
    q = b['avion']
    (ax0, ay0), (ax1, ay1) = pt(q[0], q[1]), pt(q[2], q[3])
    cordes, n = [], 0
    for x in (430, 778):
        X, Y = pt(x, 392)
        cordes += [dict(path=f'atelier_corde{x}', d=f'M{X} 108 L{X} {Y}', stroke=dict(color='#15110C', width=6)),
                   dict(path=f'atelier_corde{x}b', d=f'M{X} 108 L{X} {Y}', stroke=dict(color='#8F7750', width=3, dash=[7, 2.5])),
                   dict(path=f'atelier_palan{x}', d=f'M{X - 9} 150 C{X - 11} 138 {X + 11} 138 {X + 9} 150 L{X + 7} 170 C{X + 4} 176 {X - 4} 176 {X - 7} 170 Z', fill='#5E4A33', stroke=dict(color='#120E0A', width=2)),
                   dict(ellipse=f'atelier_palan{x}r', position=[X, 156], size=[8, 8], fill='#A98B5B', stroke=dict(color='#120E0A', width=1.4)),
                   dict(path=f'atelier_noeud{x}', d=f'M{X - 5} {Y - 8} L{X + 5} {Y - 8} L{X + 6} {Y + 1} L{X - 6} {Y + 1} Z', fill='#6E5A3C', stroke=dict(color='#120E0A', width=1.6))]
    pale = 'M-4 -6 C-6 -20 -9 -40 -6 -58 C-4 -66 5 -66 7 -58 C9 -40 6 -20 4 -6 Z'
    pales = [dict(path=f'atelier_pale{i}', rotation=45 + 90 * i, d=pale, fill=degrade(-62, 0, [0, '#C08A4A'], [.16, '#8E5F30'], [1, '#5C3B1E']), stroke=dict(color='#1A110A', width=2, join='round')) for i in range(4)]
    helice = groupe('atelier_helice', [
        groupe('atelier_pales', pales, opacity=1, bind=dict(rotation='atelierHelice', opacity=val('atelierFlou', 1, .16))),
        groupe('atelier_flou', [dict(ellipse='atelier_flou_d', position=[0, 0], size=[132, 132], fill=dict(gradient=dict(type='radial', center=[0, 0], radius=66, stops=[[0, '#C08A4A10'], [.7, '#C79A5C50'], [.93, '#E0B87470'], [1, '#E0B87400']]))),
                                *[dict(path=f'atelier_flou_{i}', rotation=180 * i, d='M0 0 L-16 -62 C-6 -67 14 -67 24 -58 Z', fill='#F0D09A30') for i in (0, 1)]],
               opacity=0, bind=dict(opacity='atelierFlou', rotation=val('atelierHelice', 0, -.35))),
        dict(ellipse='atelier_moyeu', position=[0, 0], size=[17, 17], fill=dict(gradient=dict(type='radial', center=[-2, -3], radius=11, stops=[[0, '#C8493F'], [1, '#6E201E']])), stroke=dict(color='#1A0C0A', width=2)),
        dict(ellipse='atelier_moyeu_r', position=[-2, -2.5], size=[4, 3], fill='#F0A08C')], position=[418, 285])
    avion = pivot('atelier_avion', 418, 108, [*cordes, D.image('avion', (ax0, ay0, ax1, ay1)), helice], bind=dict(rotation='atelierBalance'))
    ombre = halo('atelier_ombre', 418, 300, 250, [0, '#00000070'], [.5, '#00000038'], [1, '#00000000'], blend='normal')
    lampe = groupe('atelier_lampe', [halo('atelier_lampe_h', 66, 660, 190, [0, '#FFD58A70'], [.4, '#FFB45A28'], [1, '#FF9A3A00'])], bind=dict(opacity='atelierLampe'))
    D.scene(g, [dehors, D.image('grange'), *eau, ombre, avion, voile, lampe, poussiere],
            'atelierNuages', 'atelierVol', 'atelierMouettes', 'atelierBalance', 'atelierHelice', 'atelierFlou', atelierSoleil=.8, atelierLampe=.6, atelierPoussiere=.8)
    D.boucle(g, 'atelier_air', '12s', tr)
