"""Refuge de montagne : neige alpine qui tombe dehors derriere les 8 carreaux (3 profondeurs, etoiles froides,
lueur du crepuscule), lanterne a petrole qui vacille et eclaire le mur et les skis, cheminee vivante (braises,
flamme, etincelles qui montent, reflet chaud au parquet, lueur sur la bouilloire en cuivre et vapeur du bec),
et poussieres dorees dans la lumiere."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import groupe, halo, vapeur  # noqa: E402

# Les 8 carreaux de la fenetre, mesures sur bg-refuge.webp (montants bois et gourde/casserole exclus).
_VITRES = (
    # rangee du haut (y: 230..307)
    (262, 230, 315, 307),
    (325, 230, 396, 307),
    (418, 230, 488, 307),
    (498, 230, 562, 307),
    # rangee du bas (y: 318..556), contourne la gourde (450..495, 520..556) et la casserole (512..562, 535..556)
    (262, 318, 315, 556),
    (325, 318, 396, 556),
    (418, 318, 488, 522),
    (418, 522, 448, 556),
    (498, 318, 562, 534),
)

_CLIP_VITRES = ' '.join(f'M{x0} {y0} L{x1} {y0} L{x1} {y1} L{x0} {y1} Z' for x0, y0, x1, y1 in _VITRES)


def _neige_et_ciel(tr):
    """Neige alpine en 3 couches de profondeur + etoiles scintillantes + douce brume du soir."""
    rd = random.Random(21)
    kids = []

    # Doux halo crepusculaire froid/rose derriere les sommets enneiges
    kids.append(halo(
        'refuge_crepuscule',
        412,
        420,
        240,
        [0, '#D4DCE826'],
        [.45, '#86B8DC1C'],
        [1, '#4A82B000'],
    ))
    tr['refuge_crepuscule.opacity'] = dict(expr='.75+.25*sin(p*tau)', step='8f')

    # 10 etoiles froides qui scintillent doucement dans le ciel bleu profond du haut
    for i in range(10):
        pane = _VITRES[i % 4]
        sx = rd.uniform(pane[0] + 6, pane[2] - 6)
        sy = rd.uniform(pane[1] + 8, pane[3] - 12)
        sr = rd.uniform(1.0, 2.0)
        kids.append(dict(
            ellipse=f'refuge_etoile{i}',
            position=[round(sx, 1), round(sy, 1)],
            size=[round(sr * 2, 1), round(sr * 2, 1)],
            fill='#F2F8FF',
            opacity=0,
        ))
        freq = 2 + (i % 3)
        tr[f'refuge_etoile{i}.opacity'] = dict(expr=f'.25+.7*sin(p*tau*{freq}+{i * 1.7:.2f})^2', step='6f')

    # 3 profondeurs de flocons : lointains lents, moyens derives, proches doux et flous
    layers = (
        ('f', 24, 1.1, 1.8, 1, 10, .46, .74),   # loin
        ('m', 20, 1.9, 2.8, 1, 18, .66, .92),   # moyen
        ('n', 12, 3.0, 4.4, 2, 26, .42, .68),   # proche (leger bokeh)
    )
    y_top, y_bot = 216.0, 566.0
    span_y = y_bot - y_top
    for tag, count, r0, r1, loops, sway, op0, op1 in layers:
        for i in range(count):
            name = f'refuge_flocon_{tag}{i}'
            x0 = rd.uniform(256, 568)
            ph = rd.random()
            r = rd.uniform(r0, r1)
            op = rd.uniform(op0, op1)
            drift = rd.uniform(-16, -4)  # legere brise alpine vers la gauche
            sw = rd.uniform(sway * .55, sway * 1.15)
            # Doux flocon rond, halo supplementaire pour la couche proche
            if tag == 'n':
                node = dict(
                    ellipse=name,
                    position=[round(x0, 1), round(y_top, 1)],
                    size=[round(r * 2.4, 1), round(r * 2.4, 1)],
                    opacity=0,
                    fill=dict(gradient=dict(type='radial', center=[0, 0], radius=r * 1.2,
                                            stops=[[0, '#FFFFFFE8'], [.5, '#EAF4FFAA'], [1, '#DCEEFF00']])),
                )
            else:
                node = dict(
                    ellipse=name,
                    position=[round(x0, 1), round(y_top, 1)],
                    size=[round(r * 2, 1), round(r * 2, 1)],
                    fill='#F7FBFF',
                    opacity=0,
                )
            kids.append(node)
            q = f'mod(p*{loops}+{ph:.3f},1)'
            tr[f'{name}.y'] = dict(expr=f'{y_top:.1f}+{span_y:.1f}*{q}', step='6f')
            tr[f'{name}.x'] = dict(expr=f'{x0:.1f}+{drift:.1f}*{q}+{sw:.1f}*sin({q}*tau*{1 + i % 2}+{ph * 6.28:.2f})', step='6f')
            tr[f'{name}.opacity'] = dict(expr=f'{op:.2f}*min(1,{q}*10)*min(1,(1-{q})*10)', step='8f')

    # Legere lueur chaude de la cheminee qui se reflete sur les vitres froides
    kids.append(dict(
        path='refuge_vitre_reflet',
        d='M260 226 L566 226 L566 558 L260 558 Z',
        blend='screen',
        opacity=0,
        fill=dict(gradient=dict(type='linear', **{'from': [566, 480], 'to': [300, 300]},
                                stops=[[0, '#FFA85828'], [.45, '#FFB8700C'], [1, '#FFAA5500']])),
    ))
    tr['refuge_vitre_reflet.opacity'] = dict(expr='.7+.2*sin(p*tau*5)+.1*sin(p*tau*11)', step='4f')

    return dict(
        group='refuge_fenetre',
        clip='refuge_vitres_clip',
        children=[
            dict(path='refuge_vitres_clip', d=_CLIP_VITRES, fill='#00000000'),
            *kids,
        ],
    )


def _lanterne(tr):
    """Lanterne a petrole sur l'etagere de gauche : flamme vacillante, verre chaud et halo sur le bois."""
    lx, ly = 127, 386
    flick = '.84+.09*sin(p*tau*6)+.05*sin(p*tau*13+1.1)+.03*sin(p*tau*21+.4)'
    kids = [
        # Grand halo chaleureux qui baigne le mur de rondins et le haut des skis
        halo(
            'refuge_lanterne_mur',
            lx - 4,
            ly + 4,
            215,
            [0, '#FFC66664'],
            [.32, '#FF9E3A2C'],
            [.68, '#FF7C200C'],
            [1, '#FF681000'],
        ),
        # Lueur serree autour du verre de la lanterne
        halo(
            'refuge_lanterne_verre',
            lx,
            ly,
            66,
            [0, '#FFF6CA96'],
            [.45, '#FFD06A42'],
            [1, '#FF962800'],
        ),
        # Reflet dore sur le bord de l'etagere en bois
        dict(
            ellipse='refuge_lanterne_etagere',
            position=[102, 449],
            size=[150, 22],
            blend='screen',
            fill=dict(gradient=dict(type='radial', center=[0, 0], radius=75,
                                    stops=[[0, '#FFC86C52'], [1, '#FF923000']])),
        ),
        # Petite flamme vivante a l'interieur du verre
        dict(
            path='refuge_lanterne_flamme',
            position=[lx, ly + 8],
            d='M0 6 C-6 2 -6 -6 0 -17 C6 -6 6 2 0 6 Z',
            fill=dict(gradient=dict(type='linear', **{'from': [0, 6], 'to': [0, -17]},
                                    stops=[[0, '#FFAE38'], [.45, '#FFE888'], [1, '#FFFDF0']])),
            blend='screen',
        ),
    ]
    tr['refuge_lanterne_mur.opacity'] = dict(expr=flick, step='5f')
    tr['refuge_lanterne_mur.scale'] = dict(expr='.96+.04*sin(p*tau*6)+.02*sin(p*tau*13+1.1)', step='5f')
    tr['refuge_lanterne_verre.opacity'] = dict(expr=flick, step='5f')
    tr['refuge_lanterne_etagere.opacity'] = dict(expr=flick, step='6f')
    tr['refuge_lanterne_flamme.scaleY'] = dict(expr='.9+.14*sin(p*tau*9)+.07*sin(p*tau*17+.8)', step='4f')
    tr['refuge_lanterne_flamme.scaleX'] = dict(expr='1-.06*sin(p*tau*9)+.04*sin(p*tau*19)', step='4f')
    tr['refuge_lanterne_flamme.rotation'] = dict(expr='4*sin(p*tau*7+.4)+2.5*sin(p*tau*15)', step='4f')
    return groupe('refuge_lanterne', kids)


def _cheminee(tr):
    """Cheminee en pierre : lueur multi-harmonique, lit de braises, reflet sur la bouilloire, vapeur du bec,
    etincelles qui montent dans le conduit et lumiere dansante sur le parquet."""
    flick = '.82+.1*sin(p*tau*5)+.06*sin(p*tau*11+.7)+.04*sin(p*tau*19+1.8)'
    kids = [
        # Lit de braises rougeoyant sous la grille en fer
        dict(
            ellipse='refuge_braises',
            position=[792, 836],
            size=[108, 42],
            blend='screen',
            fill=dict(gradient=dict(type='radial', center=[0, 0], radius=54,
                                    stops=[[0, '#FF6820C0'], [.5, '#FF440A60'], [1, '#CC200000']])),
        ),
        # Lueur chaude et vive sur la voute de pierre
        halo(
            'refuge_foyer_coeur',
            786,
            764,
            235,
            [0, '#FFBA5A7C'],
            [.35, '#FF8E2A3E'],
            [1, '#FF6A1000'],
        ),
        # Reflet dore sur le ventre de la bouilloire en cuivre
        dict(
            ellipse='refuge_bouilloire_reflet',
            position=[790, 704],
            size=[62, 74],
            blend='screen',
            fill=dict(gradient=dict(type='radial', center=[0, 0], radius=37,
                                    stops=[[0, '#FFE8A068'], [.55, '#FFA03828'], [1, '#FF701000']])),
        ),
        # Lumiere chaude qui danse sur les planches du parquet devant l'atre
        dict(
            ellipse='refuge_parquet',
            position=[642, 1030],
            size=[520, 290],
            blend='screen',
            fill=dict(gradient=dict(type='radial', center=[80, -30], radius=260,
                                    stops=[[0, '#FFA84C42'], [.5, '#FF842C1E'], [1, '#FF601400']])),
        ),
        # Doux bain chaud sur le mur de rondins derriere l'avatar
        halo(
            'refuge_mur_chaud',
            600,
            740,
            260,
            [0, '#FF9E4424'],
            [.55, '#FF7C2E10'],
            [1, '#FF601400'],
        ),
    ]
    tr['refuge_braises.opacity'] = dict(expr='.68+.22*sin(p*tau*3)+.1*sin(p*tau*9+1.3)', step='5f')
    tr['refuge_foyer_coeur.opacity'] = dict(expr=flick, step='5f')
    tr['refuge_foyer_coeur.scale'] = dict(expr='.94+.07*sin(p*tau*5)+.04*sin(p*tau*11+.7)', step='5f')
    tr['refuge_bouilloire_reflet.opacity'] = dict(expr='.55+.35*sin(p*tau*5+.4)+.12*sin(p*tau*13)', step='5f')
    tr['refuge_parquet.opacity'] = dict(expr=flick, step='6f')
    tr['refuge_parquet.scaleX'] = dict(expr='.96+.05*sin(p*tau*5)+.02*sin(p*tau*11+.7)', step='6f')
    tr['refuge_mur_chaud.opacity'] = dict(expr=flick, step='6f')

    # Vapeur delicate qui s'echappe du bec de la bouilloire en cuivre (740, 628)
    vap, tv = vapeur('refuge_vapeur', 740, 628, 6, 118, 17, 8.0, 14, couleur='#F8EFE4')
    kids.append(groupe('refuge_vapeur_g', [vap], opacity=.48))
    # Adapter les expressions de vapeur (p de 0 a 1 sur 16s = 2 cycles de 8s)
    for k, v in tv.items():
        tr[k] = dict(expr=v['expr'].replace('mod(p+', 'mod(p*2+'), step='4f')

    # 16 etincelles dorees qui montent et tourbillonnent dans la cheminee
    rd = random.Random(55)
    for i in range(16):
        name = f'refuge_etincelle{i}'
        x0 = rd.uniform(744, 824)
        y0 = rd.uniform(786, 830)
        rise = rd.uniform(140, 250)
        sw = rd.uniform(10, 28)
        ph = rd.random()
        loops = rd.choice((2, 3, 4))
        s = rd.choice((2.2, 2.8, 3.6))
        kids.append(dict(
            ellipse=name,
            position=[round(x0, 1), round(y0, 1)],
            size=[s, round(s * 1.35, 1)],
            fill=rd.choice(['#FFD684', '#FFAA52', '#FFE8B0', '#FF8E3C']),
            opacity=0,
        ))
        q = f'mod(p*{loops}+{ph:.3f},1)'
        tr[f'{name}.y'] = dict(expr=f'{y0:.1f}-{rise:.1f}*{q}^0.82', step='4f')
        tr[f'{name}.x'] = dict(expr=f'{x0:.1f}+{sw:.1f}*sin({q}*tau*1.5+{ph * 6.28:.2f})*{q}-10*{q}', step='4f')
        tr[f'{name}.opacity'] = dict(expr=f'min(1,{q}*10)*(1-{q})^0.85', step='4f')

    return groupe('refuge_cheminee', kids)


def _poussieres(tr):
    """Poussieres dorees qui flottent paresseusement dans la lumiere de la lanterne et du foyer."""
    rd = random.Random(77)
    kids = []
    for i in range(14):
        left = i < 7
        px = rd.uniform(46, 250) if left else rd.uniform(570, 810)
        py = rd.uniform(290, 680) if left else rd.uniform(560, 1020)
        r = rd.uniform(1.1, 2.2)
        kids.append(dict(
            ellipse=f'refuge_poussiere{i}',
            position=[round(px, 1), round(py, 1)],
            size=[round(r * 2, 1), round(r * 2, 1)],
            fill='#FFE8B6',
            opacity=0,
        ))
        ax, ay = rd.uniform(12, 30), rd.uniform(18, 42)
        tr[f'refuge_poussiere{i}.x'] = dict(expr=f'{px:.1f}+{ax:.1f}*sin(p*tau+{i * 1.1:.2f})', step='8f')
        tr[f'refuge_poussiere{i}.y'] = dict(expr=f'{py:.1f}+{ay:.1f}*sin(p*tau+{i * 1.9:.2f})', step='8f')
        tr[f'refuge_poussiere{i}.opacity'] = dict(expr=f'.55*sin(p*tau*{1 + i % 2}+{i * .8:.2f})^2', step='8f')
    return groupe('refuge_poussieres', kids)


def applique(g):
    refuge = g['cherche']('sc_refuge')
    tr = {}
    fenetre = _neige_et_ciel(tr)
    lanterne = _lanterne(tr)
    cheminee = _cheminee(tr)
    poussieres = _poussieres(tr)

    # Animer aussi l'intensite du grand halo deja existant `glow_foyer` pour plus de relief.
    tr['glow_foyer.opacity'] = dict(expr='.78+.14*sin(p*tau*5)+.08*sin(p*tau*11+.7)', step='5f')

    # Inserer la neige, la lanterne, la cheminee enrichie et les poussieres par-dessus bg-refuge et foyer.
    refuge['children'].extend([fenetre, lanterne, cheminee, poussieres])

    # Une seule boucle de 16s qui ne tourne que quand le refuge est affiche (bgRefuge > 0).
    g['anims']['refuge_vie'] = dict(duration='16s', loop=True, tracks=tr)
    premier = next(iter(tr))
    g['anims']['refuge_vie_off'] = dict(duration='1f', tracks={premier: tr[premier]})
    g['couches'].append(dict(
        name='refuge_vie',
        entry='off',
        states=dict(off='refuge_vie_off', on='refuge_vie'),
        transitions=[
            {'from': 'off', 'to': 'on', 'when': 'bgRefuge > 0'},
            {'from': 'on', 'to': 'off', 'when': 'bgRefuge == 0'},
        ],
    ))
