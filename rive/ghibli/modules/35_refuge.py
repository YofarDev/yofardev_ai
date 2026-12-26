"""Refuge de montagne : neige alpine qui tombe dehors derriere les 8 carreaux (3 profondeurs, etoiles froides,
lueur du crepuscule) et bourrasques, lanterne a petrole qui vacille et eclaire le mur et les skis, cheminee vivante
(flamme calculee, braises, etincelles, reflet chaud au parquet, bouilloire en cuivre qui balance et fume), et
poussieres dorees dans la lumiere. Les nombres `foyer_*` viennent du Dart (hut_life.dart)."""
import json
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import degrade, groupe, halo, pivot, val, vapeur  # noqa: E402

_ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_BOITES = json.load(open(f'{_ICI}/refuge.json'))     # refuge_prep.py
_FLAMMES = json.load(open(f'{_ICI}/atre.json'))      # atre_prep.py
_PIED = (796, 848)        # pied de la flamme, derriere les buches
_CROCHET = (818, 602)     # la bouilloire pend au linteau
_BEC = (743, 660)
ETINCELLES = 12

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


def _rafale():
    """Une bourrasque de neige : trois nappes de flocons files par le vent, a trois vitesses, et un voile blanc."""
    rd = random.Random(63)
    kids = [dict(path='refuge_voile', d='M256 224 L568 224 L568 560 L256 560 Z', bind=dict(opacity='foyer_voile'),
                 fill=dict(gradient=dict(type='linear', **{'from': [568, 240], 'to': [256, 540]},
                                         stops=[[0, '#E4EEF8B0'], [.5, '#D4E2F088'], [1, '#C4D6EA60']])))]
    for k, (n, long_, larg, coul, tours) in enumerate(((46, 13, 1.5, '#E6F0FABB', 1.5), (34, 24, 2.4, '#F4F9FFDD', 2.0), (13, 40, 4.2, '#FFFFFFAA', 2.7))):
        d, L = [], 700
        for i in range(n):
            x, y, e = (i + rd.random()) * L / n, rd.uniform(130, 560), long_ * rd.uniform(.6, 1.3)
            # chaque flocon file en courbe : la bourrasque ondule
            d.append(f'M{x:.1f} {y:.1f} Q{x - e * .5:.1f} {y + e * rd.uniform(.02, .2):.1f} {x - e:.1f} {y + e * .38:.1f}')
        kids.append(dict(path=f'refuge_rafale{k}', d=' '.join(d), position=[600, 0], stroke=dict(color=coul, width=larg, cap='round'),
                         bind=dict(x=val('foyer_rafale', 600, 600 - 1100 * tours / 1.5), y=val('foyer_rafale', -60, 120 * tours / 1.5))))
    return groupe('refuge_rafale', kids)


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

    kids.append(_rafale())
    # Legere lueur chaude de la cheminee qui se reflete sur les vitres froides
    kids.append(dict(
        path='refuge_vitre_reflet',
        d='M260 226 L566 226 L566 558 L260 558 Z',
        blend='screen',
        bind=dict(opacity=val('foyer_feu', .3, 1)),
        fill=dict(gradient=dict(type='linear', **{'from': [566, 480], 'to': [300, 300]},
                                stops=[[0, '#FFA85828'], [.45, '#FFB8700C'], [1, '#FFAA5500']])),
    ))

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
    # sa lumiere vient du Dart : elle tremble, et baisse quand la bourrasque entre par les joints
    for q in kids[:3]:
        q['bind'] = dict(opacity='foyer_lanterne')
    kids[0]['bind'].update(scaleX=val('foyer_lanterne', .84, 1), scaleY=val('foyer_lanterne', .84, 1))
    tr['refuge_lanterne_flamme.scaleY'] = dict(expr='.9+.14*sin(p*tau*9)+.07*sin(p*tau*17+.8)', step='4f')
    tr['refuge_lanterne_flamme.scaleX'] = dict(expr='1-.06*sin(p*tau*9)+.04*sin(p*tau*19)', step='4f')
    tr['refuge_lanterne_flamme.rotation'] = dict(expr='4*sin(p*tau*7+.4)+2.5*sin(p*tau*15)', step='4f')
    return groupe('refuge_lanterne', kids)


def _flamme(i, im):
    """Une image de la flamme de l'atre (atre_prep.py), dessinee deux fois trop grande : halo rouge, trois aplats."""
    n, (a, b, c) = f'foyer_i{i}', im['d']
    k = [dict(path=n + 'a', d=a, fills=[dict(color='#FF4A18A0', feather=44), degrade(0, -330, [0, '#F6A63A'], [.45, '#F2902C'], [1, '#DE5A1C'])],
              stroke=dict(color='#C23C16', width=2.6, join='round'))]
    if b:
        k.append(dict(path=n + 'b', d=b, fill=degrade(0, -260, [0, '#FFD479'], [.5, '#FBC254'], [1, '#F6A23A'])))
    if c:
        k.append(dict(path=n + 'c', d=c, fill=degrade(0, -200, [0, '#FFF6D2'], [.6, '#FEEDB8'], [1, '#FFD987'])))
    return groupe(n, k)


def _patch(nom, **k):
    x0, y0, x1, y1 = _BOITES[nom]
    return dict(image=f'refuge_{nom}', src=f'assets/refuge-{nom}.webp', position=[(x0 + x1) / 2, (y0 + y1) / 2], size=[x1 - x0, y1 - y0], **k)


def _bouilloire():
    """La bouilloire en cuivre, pendue au linteau : son corps est peint, son anse et sa cremaillere sont dessinees."""
    anse = 'M790 652 C791 630 803 619 818 619 C833 619 845 630 846 652'
    return pivot('refuge_bouilloire_g', *_CROCHET, [
        dict(path='refuge_cremaillere', d='M818 596 L818 611 C818 616 824 616 824 621 C824 626 816 627 814 622',
             stroke=dict(color='#1B1210', width=4, cap='round', join='round')),
        dict(path='refuge_anse_trait', d=anse, stroke=dict(color='#1E100C', width=7.5, cap='round')),
        dict(path='refuge_anse', d=anse, stroke=dict(color='#8A4526', width=3.8, cap='round')),
        dict(path='refuge_anse_clair', d='M795 640 C798 629 807 623 817 622.5', stroke=dict(color='#D98A54', width=1.5, cap='round')),
        _patch('bouilloire'),
        # Le feu se reflete sur son ventre
        dict(ellipse='refuge_bouilloire_reflet', position=[790, 722], size=[74, 66], blend='screen',
             bind=dict(opacity=val('foyer_feu', .1, 1)),
             fill=dict(gradient=dict(type='radial', center=[0, 8], radius=37,
                                     stops=[[0, '#FFD08070'], [.55, '#FF8A3030'], [1, '#FF701000']])))],
        bind=dict(rotation='foyer_bouilloire'))


def _cheminee(tr):
    """Cheminee en pierre : flamme calculee image par image (le Dart choisit l'image, la hauteur, le penchant et la
    lumiere), braises, bouilloire qui pend et fume, etincelles et lumiere dansante sur le parquet."""
    feu = lambda a, b: val('foyer_feu', a, b)
    kids = [
        # Lueur chaude et vive sur la voute de pierre
        halo('refuge_foyer_coeur', 790, 790, 225, [0, '#FFAE4E8C'], [.35, '#FF802448'], [1, '#FF5A1000'],
             bind=dict(opacity=feu(.25, 1), scaleX=feu(.88, 1.06), scaleY=feu(.88, 1.06))),
        _bouilloire(),
        groupe('refuge_flamme', [groupe('refuge_flamme_h', [
            dict(solo='foyer_dessins', active='foyer_i0', bind=dict(active='foyer_image'),
                 children=[_flamme(i, im) for i, im in enumerate(_FLAMMES)])],
            scale=.5)], position=list(_PIED), bind=dict(rotation='foyer_p', scaleY='foyer_s')),
        _patch('buches'),
        # Les braises et le dessus des buches rougeoient
        dict(ellipse='refuge_braises', position=[792, 852], size=[128, 48], blend='screen', bind=dict(opacity=feu(.35, 1)),
             fill=dict(gradient=dict(type='radial', center=[0, 0], radius=64, stops=[[0, '#FF6820A0'], [.5, '#FF440A50'], [1, '#CC200000']]))),
        # Lumiere chaude qui danse sur les planches du parquet devant l'atre
        dict(ellipse='refuge_parquet', position=[642, 1030], size=[520, 290], blend='screen',
             bind=dict(opacity=feu(.2, 1), scaleX=feu(.9, 1.06)),
             fill=dict(gradient=dict(type='radial', center=[80, -30], radius=260,
                                     stops=[[0, '#FFA84C50'], [.5, '#FF842C24'], [1, '#FF601400']]))),
        # Doux bain chaud sur le mur de rondins derriere l'avatar
        halo('refuge_mur_chaud', 600, 740, 260, [0, '#FF9E442C'], [.55, '#FF7C2E14'], [1, '#FF601400'], bind=dict(opacity=feu(.2, 1))),
    ]

    # Vapeur qui s'echappe du bec : un filet, et une bouffee quand la bouilloire balance
    kids.append(pivot('refuge_vapeur_g', *_BEC, [vapeur('refuge_vapeur', *_BEC, 104, couleur='#F8EFE4')], bind=dict(
        opacity=val('foyer_vapeur', .5, 1), scaleX=val('foyer_vapeur', 1, 1.6), scaleY=val('foyer_vapeur', 1, 1.35))))

    # Etincelles : leurs positions viennent du Dart
    for i in range(ETINCELLES):
        s = (2.4, 3.2, 2.0)[i % 3]
        n = f'foyer_e{i}'
        kids.append(groupe(n, [halo(n + 'h', 0, 0, s * 2.2, [0, '#FF7A2890'], [1, '#FF500000'], blend='normal'),
                               dict(ellipse=n + 'c', size=[s, s], fill=('#FFE9B0', '#FFC46A', '#FFF3CF')[i % 3])],
                           position=[0, 0], opacity=0, bind=dict(x=n + 'x', y=n + 'y', opacity=n + 'o')))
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

    # Inserer la neige, la lanterne, la cheminee enrichie et les poussieres par-dessus bg-refuge.
    refuge['children'].extend([fenetre, lanterne, cheminee, poussieres])

    num = g['num']
    g['vm'].update(foyer_image=num(0), foyer_s=num(1), foyer_p=num(0), foyer_feu=num(.7), foyer_bouilloire=num(0), foyer_vapeur=num(0), vapeurImage=num(0),
                   foyer_rafale=num(0), foyer_voile=num(0), foyer_lanterne=num(.9))
    for i in range(ETINCELLES):
        g['vm'].update({f'foyer_e{i}x': num(796), f'foyer_e{i}y': num(820), f'foyer_e{i}o': num(0)})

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
