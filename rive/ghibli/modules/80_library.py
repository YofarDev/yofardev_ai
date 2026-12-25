"""Bibliotheque, la nuit : orage derriere la verriere (nuages, pluie, eclairs qui eclairent la piece), lampe, horloge a l'heure."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, defile, eclair, groupe, halo, pivot, pluie, rect, val  # noqa: E402

FENETRE = (300, 90, 530, 686)
CADRAN = (211.3, 425.8)
BALANCIER = (211.2, 534)      # le point ou la tige est accrochee


def aiguille(nom, prop, long_, large):
    x, y = CADRAN
    d = f'M0 {-long_} L{large} {-long_ * .55} L{large * .55} 5 L{-large * .55} 5 L{-large} {-long_ * .55} Z'
    return dict(group=nom, position=[x, y], bind=dict(rotation=val(prop, 0, 2 * math.pi)), children=[dict(path=nom + '_t', d=d, fill='#1C1614')])


def applique(g):
    D = Decor('library', 'bgBiblio')
    b = D.B
    nw, nh = b['nuages'][2] * .72, b['nuages'][3] * .72
    x0, y0 = 296, 78

    def nuages(dy, k=1.0):
        return lambda i: [D.image('nuages', (x0, y0 + dy, x0 + nw * k + 1, y0 + dy + nh * k))]
    ex, ey = .46, .46         # le paysage, vu de loin
    px, py = 415 - 416 * ex, 690 - 985 * ey
    q = b['dehors']
    dehors = [
        rect('bib_ciel', *FENETRE, '#16233F'),
        D.image('dehors', (px + q[0] * ex, py + q[1] * ey, px + q[2] * ex, py + q[3] * ey)),
        defile('bib_nuages_a', 'biblioNuagesA', nw, nuages(0)),
        groupe('bib_nuages_bg', [defile('bib_nuages_b', 'biblioNuagesB', nw * .8, nuages(-30, .8))], opacity=.6),
        rect('bib_lueur', *FENETRE, '#BFD8FF', blend='screen', opacity=0, bind=dict(opacity=val('eclair', 0, .62))),
        groupe('bib_foudre', [dict(solo='bib_foudres', active='bib_f0', bind=dict(active='foudre'), children=[
            eclair('bib_f0', 372, 96, 560, 5), eclair('bib_f1', 470, 100, 585, 12), eclair('bib_f2', 425, 90, 500, 23, 34, 4)])],
            opacity=0, bind=dict(opacity='foudreVue')),
        pluie('bib_pluie_a', 'pluieA', FENETRE, 26, 46, .22, 1.0, '#A9C4DE66', 3),
        pluie('bib_pluie_b', 'pluieB', FENETRE, 15, 74, .22, 1.6, '#C7DCF08C', 8),
    ]

    def balancier(nom, copie, couleur, **k):
        x, y = BALANCIER
        bas = 704
        return groupe(copie, [rect(copie + '_tige', x - 1.3, y, x + 1.3, bas - 14, couleur), D.image(nom, (x - 25, bas - 25, x + 25, bas + 25))], **k)
    x, y = BALANCIER
    piece = [
        D.image('nuit'),
        D.image('lampe', bind=dict(opacity='biblioLampe')),
        D.image('eclair', opacity=0, bind=dict(opacity='eclair')),
        dict(group='bib_vitre', clip='bib_vitre_c', children=[
            dict(rect='bib_vitre_c', position=[211, 660], size=[67, 254], fill='#00000000'),
            pivot('bib_balancier', x, y, [balancier('balancier-nuit', 'bib_bal_n', '#5B6E93'), balancier('balancier', 'bib_bal_l', '#A98F3E', bind=dict(opacity='biblioLampe'))],
                  bind=dict(rotation=val('biblioBalancier', -.078, .078, -1, 1)))]),
        aiguille('bib_heure', 'biblioHeure', 21, 2.6), aiguille('bib_minute', 'biblioMinute', 32, 1.9),
        dict(ellipse='bib_axe', position=list(CADRAN), size=[6, 6], fill='#1C1614'),
        groupe('bib_halos', [halo('bib_halo', 685, 600, 270, [0, '#FFD9925C'], [.3, '#FFBE6A2E'], [.65, '#FF9A3A10'], [1, '#FF8A2000']),
                             halo('bib_abat', 685, 598, 78, [0, '#FFF2C870'], [.6, '#FFDFA030'], [1, '#FFC97000'])],
               opacity=0, bind=dict(opacity='biblioHalo')),
    ]
    D.scene(g, [*dehors, *piece], 'pluieA', 'pluieB', 'eclair', 'foudre', 'foudreVue', 'biblioNuagesA', 'biblioNuagesB', 'biblioBalancier',
            'biblioHeure', 'biblioMinute', biblioLampe=1, biblioHalo=.8)
