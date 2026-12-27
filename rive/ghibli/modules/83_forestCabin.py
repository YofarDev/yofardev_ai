"""Foret : trois touffes et une fougere au vent, rayons et taches de soleil qui respirent, poussiere de lumiere,
un ecureuil sur la branche qui file, des feuilles qui tombent, des oiseaux."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, groupe, halo, pivot, val  # noqa: E402
from dessins import battements, dessin, suite  # noqa: E402

FEUILLES = 11      # la derniere, doree et plus grande, est celle du jeu de l'avatar


def applique(g):
    D = Decor('forestCabin', 'bgForet')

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
    feuilles = [groupe(f'foret_feuille{i}', [dessin(f'foret_feuille{i}_f', 'forestCabin', 'feuille-jeu' if i == FEUILLES - 1 else f'feuille-{i % 8}')], position=[0, -80],
                       scale=1.5 if i == FEUILLES - 1 else rd.uniform(.8, 1.15),
                       bind=dict(x=f'foretFeuille{i}X', y=f'foretFeuille{i}Y', rotation=f'foretFeuille{i}R', scaleX=f'foretFeuille{i}T')) for i in range(FEUILLES)]
    # ---- l'ecureuil : (0,0) est entre ses pattes ; ses dessins regardent a droite. Assis, il grignote de temps en temps
    qx, qy = -13, -8
    assis = groupe('foret_assis', [
        groupe('foret_queue', [dessin('foret_queue_i', 'forestCabin', 'ecureuil-queue')], position=[qx, qy], bind=dict(rotation='foretEcureuilQueue')),
        groupe('foret_corps', [dict(solo='foret_corps_dessins', active='foret_guette', children=[
            dessin('foret_guette', 'forestCabin', 'ecureuil-assis'), dessin('foret_grignote', 'forestCabin', 'ecureuil-grignote')])],
            bind=dict(scaleY=val('foretEcureuilSouffle', 1, 1.03)))])
    tr['foret_corps_dessins.active'] = [[0, 'foret_guette'], ['252f', 'foret_grignote'], ['588f', 'foret_guette']]
    saut = groupe('foret_saut', [dessin('foret_saut_i', 'forestCabin', 'ecureuil-saute')])
    course = groupe('foret_course', [dessin('foret_course_i', 'forestCabin', 'ecureuil-ramasse')])
    ecureuil = groupe('foret_ecureuil', [groupe('foret_ecureuil_s', [
        dict(solo='foret_poses', active='foret_assis', children=[assis, saut, course], bind=dict(active='foretEcureuilPose'))],
        bind=dict(scaleX='foretEcureuilSens'))], position=[600, 208],
        bind=dict(x='foretEcureuilX', y='foretEcureuilY', rotation='foretEcureuilR', opacity='foretEcureuil'))
    # ---- les oiseaux
    oiseaux, ailes = [], {}
    for i, (x, y, s) in enumerate(((0, 0, 1), (44, 26, .8), (-30, 40, .72))):
        n = f'foret_oiseau{i}'
        oiseaux.append(groupe(n, [suite(n, 'forestCabin', 'oiseau', 6)], position=[x, y], scale=s, rotation=-14))
        battements(ailes, n, 4, range(6), .07, (2, ((4, .5), (2, .7))), i * .37)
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
    D.boucle(g, 'foret_ailes', '4s', ailes)
