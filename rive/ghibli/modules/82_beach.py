"""Plage, en plein jour : cumulus qui derivent, houle et ecume qui vont et viennent sur le sable, reflets,
une mouette sur son poteau qui s'envole et revient, d'autres au loin."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, defile, degrade, groupe, halo, pivot, rect, val  # noqa: E402

RIVAGE = 876
CENTRE = 70   # le poteau et sa mouette, ramenes vers le milieu (beach_prep.py : D)


def bord(x0, x1, pas, amp, seed):
    """Un bord d'ecume festonne : points d'une courbe lisse, de gauche a droite."""
    rd = random.Random(seed)
    pts, x = [], x0
    while x <= x1:
        pts.append((x, rd.uniform(-amp, amp)))
        x += pas * rd.uniform(.7, 1.3)
    d = f'M{pts[0][0]:.1f} {pts[0][1]:.1f}'
    for (a, b), (e, f) in zip(pts, pts[1:]):
        d += f' C{a + (e - a) * .45:.1f} {b:.1f} {e - (e - a) * .45:.1f} {f:.1f} {e:.1f} {f:.1f}'
    return d, pts


def nappe(nom, y, bleu, seed, alpha):
    """La vague qui monte sur le sable : une lame d'eau transparente et sa dentelle d'ecume."""
    d, pts = bord(-120, 960, 74, 7, seed)
    eau = d + f' L{pts[-1][0]:.1f} -70 L{pts[0][0]:.1f} -70 Z'
    trous = ' '.join(bord(x, x + w, 26, 2.2, seed + i)[0].replace('M', 'M', 1) for i, (x, w) in enumerate(((-60, 130), (120, 90), (250, 160), (470, 110), (620, 170), (840, 90))))
    return groupe(nom, [
        dict(path=nom + '_eau', d=eau, fill=dict(gradient=dict(type='linear', **{'from': [0, -70], 'to': [0, 8]}, stops=[[0, bleu + '00'], [.35, bleu + 'D0'], [.8, bleu + '9A'], [1, '#E8F6F4B0']]))),
        dict(path=nom + '_ec2', position=[0, -13], d=trous, stroke=dict(color='#FFFFFF7A', width=2, cap='round')),
        dict(path=nom + '_ec', d=d, stroke=dict(color='#FFFFFFF0', width=5, cap='round', join='round')),
    ], position=[0, y], opacity=alpha)


def applique(g):
    D = Decor('beach', 'bgPlage')
    b = D.B

    def nuage(nom, x, y, w):
        q = b[nom]
        return lambda i: [D.image(nom, (x, y, x + w, y + w * (q[3] - q[1]) / (q[2] - q[0])))]
    ciel = [
        D.image('ciel', (-60, 0, 900, 700)),
        halo('plage_soleil', 800, 60, 420, [0, '#FFF6DC80'], [.4, '#FFF0C830'], [1, '#FFEAB000']),
        # chaque nuage fait un tour bien plus large que l'image : il disparait avant de revenir
        groupe('plage_petits', [groupe(f'plage_petit{i}', nuage('nuage-petit', x, y, w)(0)) for i, (x, y, w) in enumerate(((-420, 505, 230), (60, 560, 150)))],
               opacity=.85, bind=dict(x=val('plageNuagesB', 0, 1100))),
        groupe('plage_gros', nuage('nuage', -780, 150, 740)(0), bind=dict(x=val('plageNuagesA', 0, 1640))),
        groupe('plage_gros2', nuage('nuage', -640, 330, 430)(0), opacity=.92, bind=dict(x=val('plageNuagesC', 0, 1500))),
    ]
    # ---- la mer
    rd = random.Random(8)
    reflets, tr = [], {}
    for i in range(16):
        t = rd.random() ** 1.3
        x, y, w = rd.uniform(250, 832), 704 + 140 * t, 16 + 30 * t
        reflets.append(dict(path=f'plage_reflet{i}', position=[x, y], opacity=0, d=f'M{-w / 2:.1f} 0 Q0 {-1.6 - 2 * t:.1f} {w / 2:.1f} 0 Q0 {1 + t:.1f} {-w / 2:.1f} 0 Z', fill='#F2FCFF'))
        tr[f'plage_reflet{i}.opacity'] = dict(expr=f'.85*max(0,sin(p*tau*{2 + i % 3}+{i * 2.4:.2f}))^3', step='6f')
    houle = []
    for i in range(4):
        q = f'mod(p+{i / 4},1)'
        d, _ = bord(-60, 900, 120, 3, 40 + i)
        houle.append(groupe(f'plage_houle{i}', [
            dict(path=f'plage_houle{i}_o', position=[0, 5], d=d, stroke=dict(color='#1F6E9C55', width=7, cap='round')),
            dict(path=f'plage_houle{i}_b', d=d, stroke=dict(color='#EAF9FFB0', width=2.6, cap='round', dash=[90, 46, 40, 70, 130, 60]))], position=[0, 720], opacity=0))
        tr[f'plage_houle{i}.y'] = dict(expr=f'726+140*{q}^1.6', step='4f')
        tr[f'plage_houle{i}.scaleY'] = dict(expr=f'.35+1.1*{q}', step='4f')
        tr[f'plage_houle{i}.x'] = dict(expr=f'{(-1) ** i * 12}*sin({q}*3)', step='4f')
        tr[f'plage_houle{i}.opacity'] = dict(expr=f'.9*sin(pi*{q})^1', step='4f')
    mouille = groupe('plage_mouille', [dict(path='plage_sable', d=bord(-120, 960, 90, 6, 7)[0] + ' L960 -40 L-120 -40 Z', fill='#B9A47E')],
                     position=[0, 905], opacity=0, bind=dict(opacity='plageMouille'))
    vague2 = groupe('plage_v2', [nappe('plage_nappe2', RIVAGE - 6, '#6DBBD0', 21, .8)], bind=dict(y=val('plageVagueB', 0, 30), x=val('plageVagueB', 0, -26)))
    vague = groupe('plage_v1', [nappe('plage_nappe', RIVAGE - 4, '#5BB0CC', 5, .95)], bind=dict(y=val('plageVague', 0, 46), x=val('plageVague', -10, 24)))
    # ---- le poteau repasse devant l'eau : la meme image, decoupee
    poteau = dict(group='plage_poteau', clip='plage_poteau_c', children=[
        dict(path='plage_poteau_c', position=[-CENTRE, 0], d='M694.5 811 C694 807 740 807 741 811 L741.5 860 L743.5 900 L744 940 L746 1004 L745 1008 L700 1007 L698 960 L699 900 L696.5 860 Z', fill='#00000000'),
        D.image('sol')])
    transat = dict(group='plage_transat', clip='plage_transat_c', children=[
        dict(path='plage_transat_c', d='M27 812 L62 818 L68 800 L76 800 L77 818 L115 815 L142 868 L180 860 L183 884 L176 936 L118 952 L30 950 L50 880 Z', fill='#00000000'),
        D.image('sol')])
    # ---- les mouettes
    pattes = [dict(path='plage_pattes', d='M712.5 790 L711.5 808 M717.5 790 L717 808', stroke=dict(color='#3A2C14', width=3.4, cap='round')),
              dict(path='plage_pattes2', d='M712.5 790 L711.5 808 M717.5 790 L717 808', stroke=dict(color='#C08A3A', width=1.8, cap='round'))]
    assise = groupe('plage_mouette_vue', [pivot('plage_mouette', 716, 812, [*pattes, D.image('mouette')], bind=dict(scaleY=val('plageMouetteCorps', 1, 1.06), rotation=val('plageMouetteTete', 0, -.09)))],
                    position=[-CENTRE, 0], opacity=1, bind=dict(opacity='plageMouette'))
    k = .36
    px = lambda nom: [(v - o) * k for v, o in zip(b[nom], (170, 200, 170, 200))]

    def aile(nom, x, y, a):
        X, Y = (x - 45 - 170) * k, (y - 40 - 200) * k
        return dict(group='plage_' + nom.replace('-', '_'), position=[X, Y], bind=dict(scaleY=val('plageAiles', 1, a), rotation=val('plageAiles', 0, .16 if nom == 'vol-proche' else -.16)), children=[
            groupe('plage_' + nom.replace('-', '_') + '_o', [D.image(nom, px(nom))], position=[-X, -Y])])
    vol = groupe('plage_vol', [groupe('plage_vol_t', [aile('vol-loin', 168, 221, -.62), D.image('vol-corps', px('vol-corps')), aile('vol-proche', 212, 242, -.62)],
                                      bind=dict(scaleX='plageVolSens', scaleY='plageVolTaille', rotation='plageVolPente'))],
                 position=[0, 0], opacity=0, bind=dict(x='plageVolX', y='plageVolY', opacity='plageVol'))
    loin = []
    for i, (x, y, e) in enumerate(((560, 250, 1), (618, 272, .8), (590, 300, .62))):
        aileg = lambda s: dict(path=f'plage_oiseau{i}_{"g" if s < 0 else "d"}', d=f'M0 0 C{s * 7} -9 {s * 15} -9 {s * 24} -2', stroke=dict(color='#51606E', width=2.6, cap='round'))
        loin.append(groupe(f'plage_oiseau{i}', [groupe(f'plage_oiseau{i}_a', [aileg(-1), aileg(1)])], position=[x, y], scale=e))
        tr[f'plage_oiseau{i}_a.scaleY'] = dict(expr=f'.55+.75*sin(p*tau*{9 + i}+{i * 1.3})*max(0,sin(p*tau*2+{i * .5}))^.5', step='3f')
    oiseaux = groupe('plage_oiseaux', loin, position=[0, 0], bind=dict(x=val('plageOiseaux', 380, -760), y=val('plageOiseaux', 60, -70)))

    D.scene(g, [*ciel, oiseaux, D.image('sol'), *reflets, *houle, mouille, vague2, vague, transat, poteau, assise, vol],
            'plageNuagesB', 'plageVague', 'plageVagueB', 'plageMouille', 'plageMouetteCorps', 'plageMouetteTete', 'plageAiles', 'plageVol', 'plageVolPente',
            'plageOiseaux', plageNuagesA=.62, plageNuagesC=.2, plageMouette=1, plageVolX=600, plageVolY=400, plageVolTaille=1, plageVolSens=1)
    D.boucle(g, 'plage_mer', '14s', tr)
