"""Serre sous la pluie : l'eau tombe et ruisselle derriere la charpente, la brume passe entre les palmes, les grandes feuilles
et les lierres bougent, le pot pendu se balance avec son ampoule, une goutte tombe dans la vasque, un papillon passe."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, degrade, groupe, halo, pivot, pluie, val  # noqa: E402

TOIT = 'M0 0 L832 0 L832 300 L700 310 L690 292 L600 250 L520 246 L300 246 L230 262 L150 300 L100 270 L0 300 Z'
FOND = 'M212 735 L212 440 C222 372 262 322 330 290 L412 262 L500 292 C580 326 630 376 640 440 L640 735 Z'
EAU = 'M622 852 C640 838 700 832 760 832 L832 834 L832 866 L700 866 C660 865 630 861 622 852 Z'


def applique(g):
    D = Decor('greenhouse', 'bgSerre')
    b = D.B
    rd = random.Random(6)
    tr = {}

    def pose(nom, ax, ay, k, x, y):
        """La boite d'une image dont le point (ax, ay) vient en (x, y), a l'echelle k."""
        x0, y0, x1, y1 = b[nom]
        return (x + (x0 - ax) * k, y + (y0 - ay) * k, x + (x1 - ax) * k, y + (y1 - ay) * k)

    # ---- la pluie sur la verriere, puis la charpente par-dessus
    toit = dict(group='serre_toit', clip='serre_toit_c', children=[
        dict(path='serre_toit_c', d=TOIT, fill='#00000000'),
        pluie('serre_pluie_a', 'pluieA', (-20, 0, 852, 310), 34, 34, .16, 1.1, '#D6EEE466', 21),
        pluie('serre_pluie_b', 'pluieB', (-20, 0, 852, 310), 18, 58, .16, 1.7, '#E6F7EE88', 22)])
    loin = dict(group='serre_loin', clip='serre_loin_c', children=[
        dict(path='serre_loin_c', d=FOND, fill='#00000000'),
        pluie('serre_pluie_c', 'pluieA', (200, 260, 650, 735), 30, 30, .1, 1.0, '#DDF2E838', 23)])
    # des gouttes qui glissent par a-coups sur les vitres
    gouttes = []
    for i, (x, y, h) in enumerate(((352, 40, 60), (468, 60, 80), (520, 98, 60), (590, 30, 70), (300, 84, 70), (240, 60, 60), (376, 420, 90), (500, 340, 110), (312, 430, 110))):
        gouttes.append(dict(path=f'serre_goutte{i}', position=[x, y], opacity=0, d='M0 -13 C1.4 -6 2.6 -2 2.6 .6 C2.6 3.6 -2.6 3.6 -2.6 .6 C-2.6 -2 -1.4 -6 0 -13 Z', fill='#EAF8F0'))
        q = f'mod(p*{1 + i % 2}+{rd.random():.2f},1)'
        tr[f'serre_goutte{i}.y'] = dict(expr=f'{y}+{h}*({q}+.045*sin({q}*tau*3))', step='4f')
        tr[f'serre_goutte{i}.opacity'] = dict(expr=f'.75*sin(pi*{q})^.6', step='6f')

    # ---- la brume, en deux nappes qui vont et viennent
    brume = []
    for i, (x, y, r, sy, n) in enumerate(((330, 640, 210, .42, 'serreBrumeA'), (560, 740, 230, .36, 'serreBrumeB'), (420, 850, 260, .3, 'serreBrumeA'), (480, 520, 170, .4, 'serreBrumeB'))):
        s = 60 if i % 2 else -60
        brume.append(groupe(f'serre_brume{i}', [halo(f'serre_brume{i}_h', x, y, r, [0, '#D4EADF46'], [.55, '#CBE5D826'], [1, '#C4E0D300'], blend='normal', scaleY=sy)], bind=dict(x=val(n, -s, s, -1, 1))))

    # ---- les lierres et les grandes feuilles
    lierres = [
        pivot('serre_lierre_a', 172, 128, [D.image('lierre-a', pose('lierre-a', 138, 0, .27, 172, 128))], bind=dict(rotation=val('serreLierre', -.035, .035, -1, 1))),
        pivot('serre_lierre_b', 262, 232, [D.image('lierre-b', pose('lierre-b', 414, 0, .3, 262, 232))], bind=dict(rotation=val('serreLierre', .06, -.06, -1, 1))),
        pivot('serre_lierre_c', 552, 226, [D.image('lierre-c', pose('lierre-c', 689, 0, .2, 552, 226))], bind=dict(rotation=val('serreLierre', -.05, .05, -1, 1)))]
    feuilles = []
    for nom, x, y, k, rot in (('A', 8, 792, .37, 4), ('B', 22, 794, .3, 24), ('C', 32, 794, .37, 41)):
        img = groupe(f'serre_feuille{nom}_r', [D.image('feuille', pose('feuille', 413, 950, k, 0, 0))], rotation=rot)
        feuilles.append(groupe(f'serre_feuille{nom}', [img], position=[x, y], bind=dict(rotation=f'serreFeuille{nom}')))

    # ---- la lampe a petrole et la goutte qui tombe dans la vasque
    lampe = groupe('serre_lampe', [halo('serre_lampe_h', 177, 762, 190, [0, '#FFC56A8C'], [.25, '#FFAE4A48'], [1, '#FF962800'])], bind=dict(opacity='serreLampe'))
    ondes = [dict(ellipse=f'serre_onde{i}', position=[664, 852], size=[2, .7], stroke=dict(color='#E2F6EC', width=1.6),
                  bind=dict(width=val(n, 2, 120), height=val(n, .7, 26), opacity=val(n, .9, 0))) for i, n in enumerate(('serreOndeA', 'serreOndeB'))]
    vasque = dict(group='serre_vasque', clip='serre_vasque_c', children=[dict(path='serre_vasque_c', d=EAU, fill='#00000000'), *ondes])
    chute = dict(path='serre_chute', position=[664, 0], d='M0 -20 C1.6 -8 3.4 -3 3.4 1 C3.4 5 -3.4 5 -3.4 1 C-3.4 -3 -1.6 -8 0 -20 Z', fill='#E9F8F1', opacity=0,
                 bind=dict(y='serreGoutteY', opacity='serreGoutte'))

    # ---- le pot pendu : l'ampoule s'eteint par un verre sombre pose dessus
    k, px, haut = .35, 624, 66
    B = lambda x, y: (round(px + (x - 390) * k, 2), round(haut + y * k, 2))
    ax, ay = B(381, 838)
    pot = pivot('serre_pot', px, 0, [
        dict(path='serre_corde', d=f'M{px} -10 L{px} {haut + 4}', stroke=dict(color='#17120D', width=5.4)),
        dict(path='serre_corde2', d=f'M{px} -10 L{px} {haut + 4}', stroke=dict(color='#6A4A34', width=3, dash=[6, 1.6])),
        D.image('pot', pose('pot', 390, 0, k, px, haut)),
        dict(ellipse='serre_verre', position=[ax, ay], size=[50, 51], fill=dict(gradient=dict(type='radial', center=[-7, -8], radius=34, stops=[[0, '#93A89B'], [.5, '#4F665C'], [1, '#2B3B35']])),
             stroke=dict(color='#141A17', width=1.6), opacity=0, bind=dict(opacity=val('serreAmpoule', 1, 0))),
        groupe('serre_halo', [halo('serre_halo_a', ax, ay, 200, [0, '#FFE39A9C'], [.16, '#FFD07860'], [.5, '#FFB45A24'], [1, '#FF9A3A00'])], bind=dict(opacity='serreAmpoule')),
    ], bind=dict(rotation='serrePot'))

    # ---- le papillon
    trait = dict(color='#1C2A3A', width=1.4, join='round')
    aile = lambda s: groupe(f'serre_aile_{"g" if s < 0 else "d"}', [
        dict(path=f'serre_aile_h{s + 1}', d=f'M0 -1 C{s * 5} -16 {s * 19} -20 {s * 22} -13 C{s * 23} -5 {s * 12} 1 0 1 Z', fill=degrade(-18, 2, [0, '#8FD8F2'], [1, '#3E8FC8']), stroke=trait),
        dict(path=f'serre_aile_b{s + 1}', d=f'M0 1 C{s * 8} 1 {s * 17} 5 {s * 14} 12 C{s * 10} 17 {s * 3} 10 0 4 Z', fill='#5FB4DE', stroke=trait)], bind=dict(scaleX='serreAiles'))
    papillon = groupe('serre_papillon', [halo('serre_pap_h', 0, 0, 34, [0, '#A8E8FF60'], [1, '#70C0FF00']), aile(-1), aile(1),
                                          dict(path='serre_pap_c', d='M0 -8 C1.8 -6 1.8 6 0 10 C-1.8 6 -1.8 -6 0 -8 Z M0 -8 L-4 -14 M0 -8 L4 -14', fill='#1C2A3A', stroke=dict(color='#1C2A3A', width=1.2, cap='round'))],
                      bind=dict(x='serrePapillonX', y='serrePapillonY', rotation='serrePapillonR'))
    D.scene(g, [D.image('serre'), toit, D.image('charpente'), loin, *gouttes, *brume, *lierres, lampe, *feuilles, vasque, chute, pot, papillon],
            'pluieA', 'pluieB', 'serreBrumeA', 'serreBrumeB', 'serreLierre', 'serreFeuilleA', 'serreFeuilleB', 'serreFeuilleC', 'serrePot',
            'serreGoutte', 'serreGoutteY', 'serrePapillonR', serreOndeA=1, serreOndeB=1, serreAmpoule=1, serreLampe=.6, serreAiles=1, serrePapillonX=-60, serrePapillonY=300)
    D.boucle(g, 'serre_air', '12s', tr)
