"""Plage, en plein jour : cumulus qui derivent, houle volumetrique et reflets solaires, ecume peinte et dentelle qui
vont et viennent sur le sable mouille brillant, ecume des falaises, brume saline, chaise decoupee au pixel, mouette
posee sur son poteau en bois flotte qui s'envole et revient, et vol de mouettes au loin."""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, degrade, groupe, halo, pivot, val  # noqa: E402

CENTRE = 70   # le poteau et sa mouette, ramenes vers le milieu (beach_prep.py : D)

# Courbe exacte du rivage mesuree sur ref/beach.webp (x -> y) : le sable remonte legerement vers la gauche.
_SHORE_ANCHORS = (
    (-140, 859.0),
    (0, 863.0),
    (96, 866.5),
    (192, 870.0),
    (288, 874.0),
    (384, 878.0),
    (512, 880.0),
    (640, 879.5),
    (768, 879.5),
    (980, 878.5),
)


def rivage_y(x):
    """Hauteur du bord de mer naturel a l'abscisse x."""
    for (x0, y0), (x1, y1) in zip(_SHORE_ANCHORS, _SHORE_ANCHORS[1:]):
        if x <= x1:
            t = (x - x0) / (x1 - x0)
            return y0 + (y1 - y0) * t
    return _SHORE_ANCHORS[-1][1]


def _smooth_d(pts):
    """Courbe de Bezier cubique lisse traversant pts."""
    d = f'M{pts[0][0]:.1f} {pts[0][1]:.1f}'
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        cx = x0 + (x1 - x0) * .45
        cx2 = x1 - (x1 - x0) * .45
        d += f' C{cx:.1f} {y0:.1f} {cx2:.1f} {y1:.1f} {x1:.1f} {y1:.1f}'
    return d


def bord_rivage(x0, x1, pas, amp, seed, dy=0.0):
    """Bord d'ecume festonne qui epouse la courbe naturelle du rivage."""
    rd = random.Random(seed)
    pts, x = [], float(x0)
    while x <= x1:
        pts.append((x, rivage_y(x) + dy + rd.uniform(-amp, amp)))
        x += pas * rd.uniform(.68, 1.32)
    return _smooth_d(pts), pts


def ruban_ecume(pts_front, w_min, w_max, seed, shift_y=0.0):
    """Ruban d'ecume organique a epaisseur variable (facon gouache Ghibli : lobes epais, creux effiles)."""
    rd = random.Random(seed)
    n = len(pts_front)
    top, bot = [], []
    for i, (x, y) in enumerate(pts_front):
        # Epaisseur plus forte sur les festons avances, fine dans les creux.
        lobe = .5 + .5 * math.sin(i * 1.65 + seed)
        w = w_min + (w_max - w_min) * (lobe ** 1.25) * rd.uniform(.78, 1.22)
        if i == 0 or i == n - 1:
            w *= .45
        bot.append((x, y + shift_y + w * .38))
        top.append((x, y + shift_y - w * .62))
    d = _smooth_d(bot)
    rev = list(reversed(top))
    d += f' L{rev[0][0]:.1f} {rev[0][1]:.1f}'
    for (x0, y0), (x1, y1) in zip(rev, rev[1:]):
        cx = x0 + (x1 - x0) * .45
        cx2 = x1 - (x1 - x0) * .45
        d += f' C{cx:.1f} {y0:.1f} {cx2:.1f} {y1:.1f} {x1:.1f} {y1:.1f}'
    return d + ' Z'


def croissant(x, y, w, h, camber=0.0):
    """Trait de pinceau effile (cretes de houle, eclats d'ecume ou reflets liquides)."""
    hw, hh = w / 2, h / 2
    return (
        f'M{x - hw:.1f} {y:.1f}'
        f' Q{x:.1f} {y - hh - camber:.1f} {x + hw:.1f} {y:.1f}'
        f' Q{x:.1f} {y + hh - camber * .35:.1f} {x - hw:.1f} {y:.1f} Z'
    )


def houle_bande(i, seed):
    """Une vague de large en relief : creux d'ombre, crete turquoise et eclats d'ecume au pinceau."""
    rd = random.Random(seed)
    # 1. Ruban de creux sombre (large et doux, s'effile aux extremites).
    pts_ombre = [(x, rd.uniform(-3.6, 3.6)) for x in range(-60, 920, 84)]
    d_ombre = ruban_ecume(pts_ombre, 5.2, 15.0, seed + 3, shift_y=6.5)
    # 2. Crete turquoise eclairee par le soleil.
    d_crete = ruban_ecume(pts_ombre, 2.8, 8.8, seed + 9, shift_y=-1.8)
    kids = [
        dict(path=f'plage_houle{i}_o', d=d_ombre, fill='#134D766E'),
        dict(path=f'plage_houle{i}_c', d=d_crete, fill='#92E6F288'),
    ]
    # 3. Coups de pinceau blancs casses (aucun tiret regulier).
    x = -10.0 + rd.uniform(0, 42)
    k = 0
    while x < 880:
        w = rd.uniform(54, 156)
        h = rd.uniform(3.2, 7.6)
        dy = rd.uniform(-2.8, 2.6)
        cam = rd.uniform(1.8, 5.0)
        op = rd.uniform(.72, .98)
        kids.append(dict(
            path=f'plage_houle{i}_b{k}',
            d=croissant(x + w / 2, dy, w, h, cam),
            fill='#F9FEFF',
            opacity=round(op, 2),
        ))
        x += w + rd.uniform(30, 96)
        k += 1
    return groupe(f'plage_houle{i}', kids, position=[0, 720], opacity=0)


def nappe(nom, dy, colors, seed, alpha, hero=False):
    """La lame d'eau qui monte sur le sable : corps translucide, ombre sous la levre, ecume gouachee et dentelle."""
    d_front, pts = bord_rivage(-130, 970, 54 if hero else 66, 9.5 if hero else 7.0, seed, dy=dy)
    y_top = min(p[1] for p in pts) - (132 if hero else 112)
    eau = d_front + f' L{pts[-1][0]:.1f} {y_top:.1f} L{pts[0][0]:.1f} {y_top:.1f} Z'
    # Ombre d'epaisseur sous la levre blanche : la vague parait vraiment soulevee au-dessus du sable.
    ombre_lip = ruban_ecume(pts, 5.2 if hero else 3.5, 14.5 if hero else 9.0, seed + 17, shift_y=3.8)
    # Levre principale en gouache blanche epaisse sur les lobes avances, fine dans les creux.
    levre = ruban_ecume(pts, 3.2 if hero else 2.2, 13.8 if hero else 8.8, seed + 5, shift_y=0.0)
    # Sous-mousse translucide juste derriere la levre.
    sous_mousse = ruban_ecume(pts, 9.0 if hero else 6.5, 28.0 if hero else 18.0, seed + 29, shift_y=-7.5)

    kids = [
        dict(path=nom + '_ombre', d=ombre_lip, fill='#277A9B38' if hero else '#2A7C9D28'),
        dict(
            path=nom + '_eau',
            d=eau,
            fill=dict(
                gradient=dict(
                    type='linear',
                    **{'from': [0, y_top], 'to': [0, max(p[1] for p in pts) + 4]},
                    stops=colors,
                )
            ),
        ),
        dict(path=nom + '_sous', d=sous_mousse, fill='#EAF9FB68' if hero else '#E8F7FA48'),
    ]

    # Dentelle cellulaire et filaments trainants dans la lame d'eau.
    rd = random.Random(seed + 41)
    lace_count = 10 if hero else 6
    for j in range(lace_count):
        lx = -70 + j * (1020 / lace_count) + rd.uniform(-16, 16)
        lw = rd.uniform(54, 128)
        ly = rivage_y(lx) + dy - rd.uniform(10 if hero else 9, 32 if hero else 24)
        lpts = [(lx + u * lw, ly + rd.uniform(-3.0, 3.0)) for u in (0.0, .26, .52, .78, 1.0)]
        kids.append(dict(
            path=f'{nom}_lac{j}',
            d=ruban_ecume(lpts, 1.1, 3.6 if hero else 2.6, seed + 100 + j),
            fill='#FFFFFFA8' if hero else '#FFFFFF7E',
        ))

    # Anneaux et bulles d'ecume (petits ovales creux / taches laiteuses organiques).
    bubble_n = 26 if hero else 14
    for j in range(bubble_n):
        bx = rd.uniform(-60, 890)
        by = rivage_y(bx) + dy - rd.uniform(5, 42 if hero else 28)
        rx = rd.uniform(2.8, 9.8)
        ry = rx * rd.uniform(.32, .52)
        if j % 3 == 0:
            kids.append(dict(
                ellipse=f'{nom}_an{j}',
                position=[round(bx, 1), round(by, 1)],
                size=[round(rx * 2, 1), round(ry * 2, 1)],
                fill='#FFFFFF00',
                stroke=dict(color='#FFFFFF8A', width=1.4),
            ))
        else:
            kids.append(dict(
                ellipse=f'{nom}_bu{j}',
                position=[round(bx, 1), round(by, 1)],
                size=[round(rx * 1.4, 1), round(ry * 1.4, 1)],
                fill='#F5FDFF',
                opacity=round(rd.uniform(.35, .78), 2),
            ))

    kids.append(dict(path=nom + '_ec', d=levre, fill='#F8FEFF' if hero else '#F0FCFF'))
    # Touche de lumiere froide le long de l'arete de la levre.
    kids.append(dict(path=nom + '_ec_hi', d=ruban_ecume(pts, .8, 3.2 if hero else 2.1, seed + 61, shift_y=-1.4), fill='#FFFFFFE8'))
    return groupe(nom, kids, opacity=alpha), pts


def applique(g):
    D = Decor('beach', 'bgPlage')
    b = D.B
    tr = {}

    def nuage(nom, x, y, w):
        q = b[nom]
        return lambda i: [D.image(nom, (x, y, x + w, y + w * (q[3] - q[1]) / (q[2] - q[0])))]

    # ---- le ciel : halo solaire dore qui respire, voile chaud d'horizon, cirrus tres doux et cumulus
    ciel = [
        D.image('ciel', (-60, 0, 900, 700)),
        halo('plage_horizon_glow', 650, 690, 560, [0, '#FFF5DE5C'], [.45, '#E9F4FA24'], [1, '#B8E0EE00']),
        halo('plage_soleil', 800, 60, 460, [0, '#FFF8E2A5'], [.32, '#FFF1CA4A'], [.68, '#FFEAB016'], [1, '#FFEAB000']),
        halo('plage_soleil_coeur', 800, 60, 140, [0, '#FFFFFFD8'], [.5, '#FFF5D250'], [1, '#FFE8A000']),
        # chaque nuage fait un tour bien plus large que l'image : il disparait avant de revenir
        groupe('plage_petits', [groupe(f'plage_petit{i}', nuage('nuage-petit', x, y, w)(0)) for i, (x, y, w) in enumerate(((-420, 505, 230), (60, 560, 150)))],
               opacity=.88, bind=dict(x=val('plageNuagesB', 0, 1100))),
        groupe('plage_gros', nuage('nuage', -780, 150, 740)(0), bind=dict(x=val('plageNuagesA', 0, 1640))),
        groupe('plage_gros2', nuage('nuage', -640, 330, 430)(0), opacity=.93, bind=dict(x=val('plageNuagesC', 0, 1500))),
    ]
    tr['plage_soleil.scale'] = dict(expr='1+.05*sin(p*tau)', step='8f')
    tr['plage_soleil_coeur.opacity'] = dict(expr='.85+.15*sin(p*tau*2)', step='6f')

    # ---- la mer vivante (clippee proprement sous l'horizon et autour de la falaise)
    rd = random.Random(8)

    # 1. Caustiques aqua sous-marines pres du bord
    caustiques = []
    for i in range(7):
        cx = 40 + i * 130 + rd.uniform(-22, 22)
        cy = rivage_y(cx) - rd.uniform(22, 62)
        rx = rd.uniform(54, 96)
        ry = rd.uniform(9, 18)
        caustiques.append(dict(
            ellipse=f'plage_caust{i}',
            position=[round(cx, 1), round(cy, 1)],
            size=[round(rx * 2, 1), round(ry * 2, 1)],
            fill='#B5F0F2',
            blend='screen',
            opacity=0,
        ))
        tr[f'plage_caust{i}.opacity'] = dict(expr=f'.12+.14*sin(p*tau*{1 + i % 2}+{i * 1.4:.2f})^2', step='6f')
        tr[f'plage_caust{i}.x'] = dict(expr=f'{cx:.1f}+18*sin(p*tau+{i * 1.1:.2f})', step='6f')
        tr[f'plage_caust{i}.scaleX'] = dict(expr=f'.88+.24*sin(p*tau*2+{i * 1.9:.2f})', step='6f')

    # 2. Houle volumetrique en perspective (5 vagues de large)
    houle = []
    for i in range(5):
        q = f'mod(p+{i / 5:.3f},1)'
        houle.append(houle_bande(i, 40 + i * 17))
        tr[f'plage_houle{i}.y'] = dict(expr=f'696+178*{q}^1.9', step='3f')
        tr[f'plage_houle{i}.scaleY'] = dict(expr=f'.24+1.06*{q}^1.08', step='3f')
        tr[f'plage_houle{i}.x'] = dict(expr=f'{(-1) ** i * 16}*sin({q}*tau*.75+{i:.1f})', step='3f')
        tr[f'plage_houle{i}.opacity'] = dict(expr=f'.92*sin(pi*{q}^.85)^1.15', step='3f')

    # 3. Ecume qui respire au pied des falaises et des rochers a gauche
    falaise_ecume = []
    for i, (fx, fy, fw, fh) in enumerate(((236, 709, 34, 4.5), (272, 703, 42, 4.8), (308, 702, 36, 4.4), (344, 701, 48, 5.2), (382, 694, 30, 3.6))):
        falaise_ecume.append(dict(
            path=f'plage_falaise{i}',
            position=[fx, fy],
            d=croissant(0, 0, fw, fh, 1.4),
            fill='#F2FCFF',
            opacity=0,
        ))
        tr[f'plage_falaise{i}.opacity'] = dict(expr=f'.3+.65*sin(p*tau*{2 + i % 2}+{i * 1.3:.2f})^2', step='4f')
        tr[f'plage_falaise{i}.scaleX'] = dict(expr=f'.82+.32*sin(p*tau*{2 + i % 2}+{i * 1.3:.2f})^2', step='4f')

    # 4. Chemin de soleil scintillant (34 eclats en perspective vers le soleil en haut a droite)
    reflets = []
    for i in range(34):
        t = rd.random() ** 1.38
        spread = 48 + 255 * t
        center_x = 760 - 110 * t
        x = center_x + rd.uniform(-spread, spread)
        y = 696 + 170 * t
        w = 14 + 58 * t * rd.uniform(.75, 1.3)
        h = 2.0 + 5.2 * t
        reflets.append(dict(
            path=f'plage_reflet{i}',
            position=[round(x, 1), round(y, 1)],
            opacity=0,
            d=croissant(0, 0, w, h, .8 + 1.5 * t),
            fill='#FFFDF6' if i % 2 == 0 else '#EBFBFF',
        ))
        freq = 2 + (i % 4)
        tr[f'plage_reflet{i}.opacity'] = dict(expr=f'1.0*max(0,sin(p*tau*{freq}+{i * 2.17:.2f}))^2.6', step='3f')
        tr[f'plage_reflet{i}.x'] = dict(expr=f'{x:.1f}+{5 + 10 * t:.1f}*sin(p*tau+{i * 1.4:.2f})', step='5f')

    # Clip de la mer : jamais de vague sur les falaises ni dans le ciel.
    mer_surface = dict(
        group='plage_mer_surface',
        clip='plage_mer_clip',
        children=[
            dict(
                path='plage_mer_clip',
                d='M-80 714 L222 710 L264 702 L356 700 L369 690 L920 690 L920 960 L-80 960 Z',
                fill='#00000000',
            ),
            *caustiques,
            *houle,
            *falaise_ecume,
            *reflets,
        ],
    )

    # ---- sable mouille brillant + reflet du ciel
    d_wet, pts_wet = bord_rivage(-130, 970, 66, 7.5, 7, dy=46)
    y_wet_top = min(p[1] for p in pts_wet) - 56
    mouille = groupe(
        'plage_mouille',
        [
            dict(
                path='plage_sable',
                d=d_wet + f' L970 {y_wet_top:.1f} L-130 {y_wet_top:.1f} Z',
                fill=dict(
                    gradient=dict(
                        type='linear',
                        **{'from': [0, y_wet_top], 'to': [0, max(p[1] for p in pts_wet) + 4]},
                        stops=[[0, '#B59E78D8'], [.58, '#BFA983CC'], [.88, '#C8B48E88'], [1, '#D6C4A000']],
                    )
                ),
            ),
            # Reflet du ciel sur le sable mouille juste apres le retrait de la vague
            dict(
                path='plage_miroir',
                d=d_wet + f' L970 {y_wet_top:.1f} L-130 {y_wet_top:.1f} Z',
                blend='screen',
                fill=dict(
                    gradient=dict(
                        type='linear',
                        **{'from': [0, y_wet_top], 'to': [0, max(p[1] for p in pts_wet)]},
                        stops=[[0, '#8AD0E444'], [.55, '#BBE8F032'], [1, '#E6F7FA00']],
                    )
                ),
            ),
        ],
        opacity=0,
        bind=dict(opacity='plageMouille'),
    )

    # ---- dentelle de retrait laissee sur le sable humide
    d_ret, pts_ret = bord_rivage(-130, 970, 52, 8.0, 91, dy=26)
    retrait = groupe(
        'plage_retrait',
        [
            dict(path='plage_retrait_l1', d=ruban_ecume(pts_ret, 1.2, 4.2, 92), fill='#F4FDFF68'),
            dict(path='plage_retrait_l2', d=ruban_ecume(pts_ret, .9, 2.8, 93, shift_y=-11), fill='#EAF9FC52'),
        ],
        opacity=0,
        bind=dict(opacity=val('plageMouille', 0, .72), y=val('plageVague', -12, 10)),
    )

    # ---- deux nappes de vague hors phase, courbe exacte du rivage et ecume peinte
    nappe2, _ = nappe(
        'plage_nappe2',
        -6,
        [[0, '#3C94B600'], [.42, '#4BA6C240'], [.68, '#66BDD4B0'], [.88, '#9ADCE6C8'], [.96, '#D4F3F6CE'], [1, '#FFFFFFD8']],
        21,
        .88,
        hero=False,
    )
    vague2 = groupe('plage_v2', [nappe2], bind=dict(y=val('plageVagueB', -4, 34), x=val('plageVagueB', 0, -24)))

    nappe1, pts1 = nappe(
        'plage_nappe',
        -3,
        [[0, '#318EB000'], [.38, '#3E9EBC38'], [.62, '#5BB5CEE0'], [.82, '#8AD2DFDA'], [.93, '#CBEFF2D8'], [1, '#FFFFFFE4']],
        5,
        .98,
        hero=True,
    )
    # Embruns fins et scintillants le long des cretes de la vague principale
    embruns = []
    for j in range(14):
        idx = 1 + (j * (len(pts1) - 2)) // 14
        sx, sy = pts1[idx]
        sr = rd.uniform(1.4, 3.2)
        embruns.append(dict(
            ellipse=f'plage_embrun{j}',
            position=[round(sx + rd.uniform(-14, 14), 1), round(sy - rd.uniform(3, 15), 1)],
            size=[round(sr * 2, 1), round(sr * 2, 1)],
            fill='#FFFFFF',
            opacity=0,
        ))
        tr[f'plage_embrun{j}.opacity'] = dict(expr=f'.82*max(0,sin(p*tau*{2 + j % 3}+{j * 1.1:.2f}))^4', step='3f')
        tr[f'plage_embrun{j}.y'] = dict(expr=f'{sy - 5:.1f}-14*max(0,sin(p*tau*{2 + j % 3}+{j * 1.1:.2f}))', step='3f')

    vague = groupe(
        'plage_v1',
        [nappe1, groupe('plage_embruns', embruns, bind=dict(opacity=val('plageVague', .1, 1.0)))],
        bind=dict(y=val('plageVague', -4, 52), x=val('plageVague', -12, 24)),
    )

    # ---- le transat : vrai calque RGBA decoupe au pixel (plus aucun polygone grossier !)
    transat = groupe('plage_transat', [D.image('transat')]) if 'transat' in b else dict(
        group='plage_transat',
        clip='plage_transat_c',
        children=[
            dict(path='plage_transat_c', d='M27 812 L62 818 L68 800 L76 800 L77 818 L115 815 L142 868 L180 860 L183 884 L176 936 L118 952 L30 950 L50 880 Z', fill='#00000000'),
            D.image('sol'),
        ],
    )

    # ---- rebord du parasol au-dessus de la houle (jamais de vague sur la toile rayee)
    parasol = groupe('plage_parasol', [D.image('parasol')]) if 'parasol' in b else groupe('plage_parasol', [])

    # ---- le poteau en bois flotte (vrai calque RGBA retro Ghibli) + ombre portee + herbes animees
    if 'poteau' in b:
        # Ombre portee douce sur le sable vers la gauche (meme soleil haut-droite que le transat)
        ombre_poteau = groupe('plage_poteau_ombre', [
            dict(
                path='plage_poteau_ombre_p',
                d='M650 1002 L512 1006 C504 1006 502 1000 510 997 L612 992 Z',
                fill='#9B896C72',
            ),
            dict(
                ellipse='plage_poteau_contact',
                position=[648, 1001],
                size=[92, 16],
                fill='#8B7A5E58',
            ),
        ])
        poteau = groupe('plage_poteau', [ombre_poteau, D.image('poteau')])
    else:
        poteau = dict(
            group='plage_poteau',
            clip='plage_poteau_c',
            children=[
                dict(path='plage_poteau_c', position=[-CENTRE, 0], d='M694.5 811 C694 807 740 807 741 811 L741.5 860 L743.5 900 L744 940 L746 1004 L745 1008 L700 1007 L698 960 L699 900 L696.5 860 Z', fill='#00000000'),
                D.image('sol'),
            ],
        )

    # Brins d'herbe au pied du poteau qui ondulent dans la brise marine
    herbes = []
    px_base = 648
    for i, (dx, h, lean) in enumerate(((-40, 13, -7), (-35, 17, -9), (38, 12, 7), (43, 16, 9))):
        herbes.append(pivot(
            f'plage_herbe{i}',
            px_base + dx,
            1002,
            [dict(
                path=f'plage_herbe{i}_p',
                d=f'M{px_base + dx:.1f} 1002 C{px_base + dx + lean * .2:.1f} {1002 - h * .5:.1f} {px_base + dx + lean * .6:.1f} {1002 - h * .85:.1f} {px_base + dx + lean:.1f} {1002 - h:.1f}',
                stroke=dict(color='#758458', width=2.0, cap='round'),
            )],
        ))
        tr[f'plage_herbe{i}.rotation'] = dict(expr=f'{4.0 + i:.1f}*sin(p*tau*{2 + i % 2}+{i * .9:.2f})', step='4f')

    # ---- brume saline doree qui derive doucement au-dessus de la mer
    brume = []
    for i in range(10):
        mx = rd.uniform(20, 810)
        my = rd.uniform(620, 870)
        mr = rd.uniform(1.2, 2.5)
        brume.append(dict(
            ellipse=f'plage_brume{i}',
            position=[round(mx, 1), round(my, 1)],
            size=[round(mr * 2, 1), round(mr * 2, 1)],
            fill='#FFFDF2',
            opacity=0,
        ))
        tr[f'plage_brume{i}.x'] = dict(expr=f'{mx:.1f}+42*sin(p*tau+{i * .7:.2f})', step='8f')
        tr[f'plage_brume{i}.y'] = dict(expr=f'{my:.1f}-18*sin(p*tau+{i * 1.3:.2f})', step='8f')
        tr[f'plage_brume{i}.opacity'] = dict(expr=f'.35*sin(p*tau*{1 + i % 2}+{i * 1.6:.2f})^2', step='8f')

    # ---- les mouettes (hero posee + hero en vol)
    pattes = [
        dict(path='plage_pattes', d='M712.5 790 L711.5 808 M717.5 790 L717 808', stroke=dict(color='#4B3926', width=3.2, cap='round')),
        dict(path='plage_pattes2', d='M712.5 790 L711.5 808 M717.5 790 L717 808', stroke=dict(color='#C69449', width=1.8, cap='round')),
    ]
    if 'mouette-propre' in b:
        # La nouvelle mouette retro Ghibli a deja ses propres pattes palmees peintes.
        assise = groupe(
            'plage_mouette_vue',
            [pivot('plage_mouette', 648, 832, [D.image('mouette-propre')],
                   bind=dict(scaleY=val('plageMouetteCorps', 1, 1.05), rotation=val('plageMouetteTete', 0, -.08)))],
            opacity=1,
            bind=dict(opacity='plageMouette'),
        )
    else:
        assise = groupe(
            'plage_mouette_vue',
            [pivot('plage_mouette', 716, 812, [*pattes, D.image('mouette')],
                   bind=dict(scaleY=val('plageMouetteCorps', 1, 1.06), rotation=val('plageMouetteTete', 0, -.09)))],
            position=[-CENTRE, 0],
            opacity=1,
            bind=dict(opacity='plageMouette'),
        )

    # Mouette en vol (1024x1024 Porco Rosso -> centre corps=(512,600), epaules=(418,560) et (538,580))
    k = .24
    ox_f, oy_f = 512, 600
    px = lambda nom: [(b[nom][0] - ox_f) * k, (b[nom][1] - oy_f) * k, (b[nom][2] - ox_f) * k, (b[nom][3] - oy_f) * k]

    def aile(nom, sx, sy, a):
        X, Y = (sx - ox_f) * k, (sy - oy_f) * k
        return dict(
            group='plage_' + nom.replace('-', '_'),
            position=[X, Y],
            bind=dict(scaleY=val('plageAiles', 1, a), rotation=val('plageAiles', 0, .14 if nom == 'vol-proche' else -.14)),
            children=[groupe('plage_' + nom.replace('-', '_') + '_o', [D.image(nom, px(nom))], position=[-X, -Y])],
        )

    vol = groupe(
        'plage_vol',
        [groupe(
            'plage_vol_t',
            [aile('vol-loin', 418, 560, -.72), D.image('vol-corps', px('vol-corps')), aile('vol-proche', 538, 580, -.72)],
            bind=dict(scaleX='plageVolSens', scaleY='plageVolTaille', rotation='plageVolPente'),
        )],
        position=[0, 0],
        opacity=0,
        bind=dict(x='plageVolX', y='plageVolY', opacity='plageVol'),
    )

    # ---- vol de mouettes gracieuses au loin (silhouettes effilees creme/ardoise, vol plane organique)
    loin = []
    for i, (x, y, e) in enumerate(((520, 242, 1.0), (576, 266, .82), (552, 298, .66), (626, 250, .58), (484, 276, .52))):
        def aile_l(s, idx=i):
            return dict(
                path=f'plage_oiseau{idx}_{"g" if s < 0 else "d"}',
                d=f'M0 0 C{s * 8} -10 {s * 18} -9 {s * 28} -2 C{s * 19} -5 {s * 9} -4 0 2 Z',
                fill='#5D6D7B',
            )
        def aile_hi(s, idx=i):
            return dict(
                path=f'plage_oiseau{idx}_{"g" if s < 0 else "d"}_h',
                d=f'M0 -1 C{s * 8} -10.5 {s * 17} -9.5 {s * 25} -3',
                stroke=dict(color='#EEF4F7C0', width=1.4, cap='round'),
            )
        loin.append(groupe(
            f'plage_oiseau{i}',
            [groupe(f'plage_oiseau{i}_a', [aile_l(-1), aile_l(1), aile_hi(-1), aile_hi(1)])],
            position=[x, y],
            scale=e,
        ))
        tr[f'plage_oiseau{i}_a.scaleY'] = dict(expr=f'.5+.72*sin(p*tau*{8 + i}+{i * 1.3})*max(0,sin(p*tau*2+{i * .5}))^.55', step='3f')
        tr[f'plage_oiseau{i}.y'] = dict(expr=f'{y}+{8 + 3 * (i % 2)}*sin(p*tau*2+{i * 1.1:.2f})', step='6f')
    oiseaux = groupe('plage_oiseaux', loin, position=[0, 0], bind=dict(x=val('plageOiseaux', 380, -760), y=val('plageOiseaux', 60, -70)))

    D.scene(
        g,
        [
            *ciel,
            oiseaux,
            D.image('sol'),
            mer_surface,
            parasol,
            mouille,
            retrait,
            vague2,
            vague,
            transat,
            poteau,
            *herbes,
            *brume,
            assise,
            vol,
        ],
        'plageNuagesB', 'plageVague', 'plageVagueB', 'plageMouille', 'plageMouetteCorps', 'plageMouetteTete', 'plageAiles', 'plageVol', 'plageVolPente',
        'plageOiseaux', plageNuagesA=.62, plageNuagesC=.2, plageMouette=1, plageVolX=600, plageVolY=400, plageVolTaille=1, plageVolSens=1,
    )
    D.boucle(g, 'plage_mer', '14s', tr)
