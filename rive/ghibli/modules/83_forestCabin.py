"""Foret : trois touffes et une fougere au vent, rayons et taches de soleil qui respirent, poussiere de lumiere,
un ecureuil sur la branche qui file, des feuilles qui tombent, des oiseaux."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, groupe, halo, pivot, val  # noqa: E402

FEUILLES = 10


def applique(g):
    D = Decor('forestCabin', 'bgForet')
    b = D.B

    def touffe(nom, x, y, prop, deg):
        r = deg * 3.14159 / 180
        return pivot('foret_' + nom.replace('-', '_'), x, y, [D.image(nom)], bind=dict(rotation=val(prop, -r, r, -1, 1)))
    tr = {}
    rd = random.Random(12)
    # ---- la poussiere dans la lumiere
    grains = []
    for i in range(18):
        x, y, r = rd.uniform(200, 640), rd.uniform(300, 900), rd.uniform(1.4, 3)
        grains.append(dict(ellipse=f'foret_grain{i}', position=[x, y], size=[2 * r, 2 * r], fill='#FFF9CF', opacity=0))
        k, ph = 1 + i % 2, rd.uniform(0, 6.28)
        tr[f'foret_grain{i}.x'] = dict(expr=f'{x:.1f}+{rd.uniform(14, 34):.1f}*sin(p*tau*{k}+{ph:.2f})', step='12f')
        tr[f'foret_grain{i}.y'] = dict(expr=f'{y:.1f}+{rd.uniform(10, 26):.1f}*cos(p*tau*{k}+{ph:.2f})', step='12f')
        tr[f'foret_grain{i}.opacity'] = dict(expr=f'.85*max(0,sin(p*tau*{2 + i % 3}+{ph * 2:.2f}))^2', step='12f')
    # ---- les feuilles qui tombent : chacune a sa place et son angle, ecrits par l'app
    feuilles = []
    for i in range(FEUILLES):
        col = ('#3E7A3A', '#7FA63C', '#A9BE4E', '#2F6B40', '#C7C35A')[i % 5]
        feuilles.append(groupe(f'foret_feuille{i}', [
            dict(path=f'foret_feuille{i}_f', d='M0 -13 C8 -7 8 5 0 13 C-8 5 -8 -7 0 -13 Z', fill=col, stroke=dict(color='#1E3D27', width=1.2)),
            dict(path=f'foret_feuille{i}_n', d='M0 -11 L0 15', stroke=dict(color='#1E3D2788', width=1))],
            position=[0, -80], scale=rd.uniform(.95, 1.4), bind=dict(x=f'foretFeuille{i}X', y=f'foretFeuille{i}Y', rotation=f'foretFeuille{i}R', scaleX=f'foretFeuille{i}T')))
    # ---- l'ecureuil : (0,0) est entre ses pattes ; il regarde a droite sur la planche
    e = .38
    px = lambda n, ox, oy: [(v - o) * e for v, o in zip(b[n], (ox, oy, ox, oy))]
    qx, qy = (160 - 225) * e, (296 - 326) * e
    assis = groupe('foret_assis', [
        groupe('foret_queue', [groupe('foret_queue_o', [D.image('queue', px('queue', 225, 326))], position=[-qx, -qy])], position=[qx, qy], bind=dict(rotation='foretEcureuilQueue')),
        groupe('foret_corps', [D.image('assis', px('assis', 225, 326))], bind=dict(scaleY=val('foretEcureuilSouffle', 1, 1.035)))])
    saut = groupe('foret_saut', [D.image('saut', px('saut', 950, 326))])
    course = groupe('foret_course', [D.image('course', px('course', 190, 726))])
    ecureuil = groupe('foret_ecureuil', [groupe('foret_ecureuil_s', [
        dict(solo='foret_poses', active='foret_assis', children=[assis, saut, course], bind=dict(active='foretEcureuilPose'))],
        bind=dict(scaleX='foretEcureuilSens'))], position=[600, 208],
        bind=dict(x='foretEcureuilX', y='foretEcureuilY', rotation='foretEcureuilR', opacity='foretEcureuil'))
    # ---- les oiseaux
    oiseaux = []
    for i, (x, y, s) in enumerate(((0, 0, 1), (44, 26, .8), (-30, 40, .72))):
        aile = lambda k: dict(path=f'foret_oiseau{i}_{"g" if k < 0 else "d"}', d=f'M0 0 C{k * 5} -8 {k * 12} -10 {k * 20} -5 C{k * 13} -4 {k * 7} 0 0 4 Z', fill='#1F4034')
        oiseaux.append(groupe(f'foret_oiseau{i}', [groupe(f'foret_oiseau{i}_a', [aile(-1), aile(1)]), dict(ellipse=f'foret_oiseau{i}_c', position=[0, 2], size=[7, 13], rotation=70, fill='#1F4034')], position=[x, y], scale=s))
        tr[f'foret_oiseau{i}_a.scaleY'] = dict(expr=f'.2+1.1*sin(p*tau*{40 + 3 * i}+{i * 1.3})', step='3f')
    vol = groupe('foret_oiseaux', oiseaux, bind=dict(x=val('foretOiseaux', 60, 760), y=val('foretOiseaux', 470, 250)))
    D.scene(g, [
        D.image('sol'),
        halo('foret_lampe', 131, 602, 46, [0, '#FFD98AE0'], [.45, '#FFB85A70'], [1, '#FF9A3A00'], opacity=0, bind=dict(opacity='foretLampe')),
        vol,
        groupe('foret_taches', [D.image('taches', blend='screen')], opacity=.3, bind=dict(opacity='foretTaches', x=val('foretVentA', -5, 5, -1, 1))),
        touffe('fougere', 236, 955, 'foretVentC', 2.6),
        touffe('touffe-c', 610, 40, 'foretVentC', 2.2), touffe('touffe-b', 450, 175, 'foretVentB', 1.9), D.image('branche'),
        ecureuil,
        touffe('touffe-a', 380, 10, 'foretVentA', 1.2),
        groupe('foret_rayon_a', [D.image('rayon-a', blend='screen')], opacity=.6, bind=dict(opacity='foretRayonA')),
        groupe('foret_rayon_b', [D.image('rayon-b', blend='screen')], opacity=.6, bind=dict(opacity='foretRayonB')),
        groupe('foret_grains', grains, opacity=.8, bind=dict(opacity='foretPoussiere')),
        *feuilles,
    ], 'foretVentA', 'foretVentB', 'foretVentC', 'foretLampe', 'foretEcureuilPose', 'foretEcureuilQueue', 'foretEcureuilSouffle', 'foretEcureuilR', 'foretOiseaux',
        *[f'foretFeuille{i}{k}' for i in range(FEUILLES) for k in 'XR'],
        **{f'foretFeuille{i}Y': -80 for i in range(FEUILLES)}, **{f'foretFeuille{i}T': 1 for i in range(FEUILLES)},
        foretEcureuil=1, foretEcureuilX=560, foretEcureuilY=185, foretEcureuilSens=-1, foretRayonA=.6, foretRayonB=.6, foretTaches=.3, foretPoussiere=.8)
    D.boucle(g, 'foret_air', '12s', tr)
