"""Vaisseau : etoiles, voie lactee et nuages qui tournent autour de la planete, aurore, villes qui clignotent, meteore,
soleil qui se leve sur l'horizon, grand bond, navette, lampes qu'on eteint avec la chainette, fougere, radio.
Le ciel est calcule par deepSpace_ciel_prep.py."""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import ICI, Decor, degrade, groupe, halo, pivot, rect, val  # noqa: E402

CX, CY, R = 545, 1950, 1483              # le centre et le rayon de la planete, loin sous le hublot
TOUR = 24                                # degres : le ciel se repete tous les 24, le hublot en montre 17
HUBLOT = ('M400 160 C510 160 580 220 610 280 C632 325 640 380 640 440 L640 540 C640 640 600 683 500 683 L300 683 C200 683 162 625 162 520 L162 460 '
          'C162 330 200 235 270 192 C310 168 350 160 400 160 Z')
CHAINE = (196, 150)


def polaire(deg, h):
    """Un point du ciel : son angle depuis le milieu du hublot et sa hauteur au-dessus de l'horizon."""
    a = math.radians(deg - 90 - 5.2)
    return (R + h) * math.cos(a), (R + h) * math.sin(a)


def tourne(nom, prop, copie):
    """Ce qui tourne autour de la planete, en deux exemplaires a un tour l'un de l'autre."""
    # `rotation` est en degres sur un noeud, en radians dans un `bind`
    return groupe(nom, [groupe(f'{nom}_{i}', copie(i), rotation=i * TOUR) for i in (0, 1)], position=[CX, CY], bind=dict(rotation=val(prop, 0, -math.radians(TOUR))))


# le soleil suit l'horizon d'un bord a l'autre du hublot (degres depuis le haut de la planete)
LEVER, COUCHER = -13.6, 2.6
AURORES, METEORES, JETS = 16, 20, 8
VEILLEE = 32                             # secondes : un tour de l'aurore


def applique(g):
    D = Decor('deepSpace', 'bgVaisseau')
    b = D.B
    tr = {}
    boites = json.load(open(f'{ICI}/deepSpace_ciel.json'))
    ciel = lambda nom, **k: D.image('ciel-' + nom, boites[nom], **{'blend': 'screen', **k})

    def voie(k):
        # la bande passe derriere les etoiles et tourne avec elles
        x, y = polaire(-1, 196)
        return [groupe(f'vaisseau_voie{k}', [ciel('voie')], position=[x, y], rotation=-6.2, opacity=.82)]

    def etoiles(k):
        rd = random.Random(31)
        out, fixes = [], ''
        for i in range(150):
            x, y = polaire(rd.uniform(-9, TOUR - 9), 18 + 330 * rd.random() ** .8)
            r = rd.choice((.8, .8, 1, 1.2, 1.7))
            if i < 130:
                fixes += f'M{x - r:.1f} {y:.1f} L{x:.1f} {y - r:.1f} L{x + r:.1f} {y:.1f} L{x:.1f} {y + r:.1f} Z '
                continue
            n = f'vaisseau_etoile{k}_{i}'
            e = 3.2 + 2 * rd.random()
            out.append(dict(path=n, position=[x, y], fill='#EAF4FF', d=f'M0 {-e:.1f} L.9 -.9 L{e:.1f} 0 L.9 .9 L0 {e:.1f} L-.9 .9 L{-e:.1f} 0 L-.9 -.9 Z'))
            tr[n + '.opacity'] = dict(expr=f'.55+.45*sin(p*tau*{1 + i % 4}+{i})', step='12f')
            tr[n + '.scale'] = dict(expr=f'.85+.25*sin(p*tau*{1 + i % 4}+{i})', step='12f')
        return [dict(path=f'vaisseau_fixes{k}', d=fixes, fill='#D9E8F4C8'), *out]

    def nuages(k):
        out = []
        for nom, deg, h, w, a in (('nuage-a', -5.5, -30, 190, .95), ('nuage-b', 1.5, -62, 150, .85), ('nuage-a', 7.5, -96, 150, .7), ('nuage-b', 12, -40, 120, .9)):
            q = b[nom]
            x, y = polaire(deg, h)
            hh = w * (q[3] - q[1]) / (q[2] - q[0]) * .5
            out.append(D.image(nom, (x - w / 2, y - hh / 2, x + w / 2, y + hh / 2), rotation=deg - 5.2, opacity=a))
        return out
    # ---- les villes : des lueurs posees sur les carrefours les plus clairs, qui clignotent a peine
    villes = []
    for i, (x, y) in enumerate(((579, 583), (482, 622), (520, 650), (560, 624), (440, 616), (600, 655), (330, 654), (392, 676), (543, 676), (610, 600))):
        villes.append(halo(f'vaisseau_ville{i}', x, y, 9 + i % 3 * 3, [0, '#FFE2A0D0'], [.4, '#FFC46A50'], [1, '#FFB04A00'], opacity=.6))
        tr[f'vaisseau_ville{i}.opacity'] = dict(expr=f'.5+.4*sin(p*tau*{2 + i % 4}+{i * 1.7:.1f})', step='12f')
    meteore = groupe('vaisseau_meteore', [dict(solo='vaisseau_meteores', active='vaisseau_met0', bind=dict(active='vaisseauMeteoreImage'),
                                               children=[groupe(f'vaisseau_met{i}', [ciel(f'meteore-{i}')]) for i in range(METEORES)])],
                     opacity=0, bind=dict(opacity='vaisseauMeteore', x='vaisseauMeteoreX'))
    noir = dict(color='#0C141C', width=1.6, join='round')
    navette = groupe('vaisseau_navette', [
        dict(solo='vaisseau_jets', active='vaisseau_jet0', bind=dict(active='vaisseauJet'), position=[-34, 2],
             children=[groupe(f'vaisseau_jet{i}', [ciel(f'jet-{i}')]) for i in range(JETS)]),
        dict(path='vaisseau_navette_aile', d='M-24 -3 L-34 -22 L-20 -21 L2 -4 Z', fill='#8C3F35', stroke=noir),
        dict(path='vaisseau_navette_c', d='M-36 -6 C-14 -12 18 -12 42 2 C24 12 -14 13 -36 9 C-39 4 -39 -1 -36 -6 Z', fill=degrade(-12, 12, [0, '#D8D5C4'], [.55, '#A9A898'], [1, '#5F6A6C']), stroke=noir),
        dict(path='vaisseau_navette_v', d='M14 -7 C24 -6 31 -2 34 1 L17 1 Z', fill='#8FD6E4', stroke=noir),
        dict(path='vaisseau_navette_b', d='M-22 4 L20 5', stroke=dict(color='#B4503F', width=3)),
        dict(path='vaisseau_navette_a2', d='M-20 6 L-32 19 L-14 18 L4 7 Z', fill='#A44A3D', stroke=noir),
        dict(ellipse='vaisseau_navette_p', position=[-27, -22], size=[5, 5], fill='#FFD27A')],
        # elle arrive de loin, grandit et se redresse
        bind=dict(x=val('vaisseauNavette', 90, 900), y=val('vaisseauNavetteY', 440, 226), rotation=val('vaisseauNavette', -.36, .07),
                  scaleX=val('vaisseauNavette', .5, 1.45), scaleY=val('vaisseauNavette', .5, 1.45)))
    tr['vaisseau_navette_p.opacity'] = dict(expr='.5+.5*sin(p*tau*7)', step='6f')

    # ---- l'aurore : deux dessins voisins se fondent, le rideau ondule ; elle s'efface dans le jour
    au = {}
    rideau = []
    pas = VEILLEE / AURORES
    s = lambda t: f'{round(t * 60)}f'
    for i in range(AURORES):
        n = f'vaisseau_aurore{i}'
        rideau.append(groupe(n, [ciel(f'aurore-{i}')], opacity=0))
        if i == 0:
            au[n + '.opacity'] = [[0, 1], [s(pas), 0, 'linear'], [s(VEILLEE - pas), 0, 'hold'], [s(VEILLEE), 1, 'linear']]
        else:
            au[n + '.opacity'] = [[0, 0], *([[s((i - 1) * pas), 0, 'hold']] if i > 1 else []), [s(i * pas), 1, 'linear'], [s((i + 1) * pas), 0, 'linear'],
                                  *([[s(VEILLEE), 0, 'hold']] if i < AURORES - 1 else [])]
    au['vaisseau_aurore_v.opacity'] = dict(expr='.62+.38*sin(p*tau*2+1)', step='30f')
    aurore = groupe('vaisseau_aurore', [groupe('vaisseau_aurore_j', [groupe('vaisseau_aurore_v', rideau)], bind=dict(opacity=val('vaisseauSoleil', 1, .25)))],
                    bind=dict(opacity='vivant'))

    # ---- le soleil : il tourne autour du centre de la planete, qui le cache quand il est bas
    def suit(nom, kids, **k):
        k.setdefault('bind', {}).update(rotation=val('vaisseauSoleilX', math.radians(LEVER), math.radians(COUCHER)))
        return groupe(nom, kids, position=[CX, CY], **k)
    disque = suit('vaisseau_soleil', [groupe('vaisseau_soleil_h', [
        ciel('eclat-0'), groupe('vaisseau_eclat', [ciel('eclat-1')], opacity=0, bind=dict(opacity='vaisseauEclat'))],
        bind=dict(y=val('vaisseauSoleilY', -R + 26, -R - 30)))], opacity=0, bind=dict(opacity='vaisseauSoleil'))
    aube = suit('vaisseau_aube', [ciel('aube')], opacity=0, bind=dict(opacity='vaisseauSoleil'))
    mer = suit('vaisseau_mer', [ciel('mer')], opacity=0, bind=dict(opacity='vaisseauSoleil'))
    bain = suit('vaisseau_bain', [halo('vaisseau_bain_h', 0, -R - 8, 210, [0, '#FFB868A0'], [.25, '#FF8E3C40'], [.6, '#F0704412'], [1, '#E0603000'])],
                opacity=0, bind=dict(opacity='vaisseauSoleil'))
    # la vitre renvoie le soleil, de l'autre cote de son centre
    reflets = groupe('vaisseau_reflets', [
        groupe(f'vaisseau_reflet{i}', [halo(f'vaisseau_reflet{i}_h', 0, 0, r_, [0, c + a0], [.82, c + a1], [1, c + '00'])], bind=dict(x=val('vaisseauSoleilX', 400 + k * 190, 400 - k * 190)), position=[400, 440 - k * 170])
        for i, (k, r_, c, a0, a1) in enumerate(((.42, 13, '#FFD9A0', '0A', '18'), (.8, 26, '#8FE0C8', '05', '10'), (1.02, 9, '#FFB08A', '0E', '1C')))],
        opacity=0, bind=dict(opacity='vaisseauSoleil'))

    traits = groupe('vaisseau_traits_v', [tourne('vaisseau_traits', 'vaisseauTraits', lambda k: [groupe(f'vaisseau_bond{k}', [ciel('bond')], rotation=-5.2)])],
                    opacity=0, bind=dict(opacity='vaisseauBond'))
    pale = lambda nom, kids, prop, fin: groupe(nom, kids, bind=dict(opacity=val(prop, 1, fin)))
    dehors = dict(group='vaisseau_dehors', clip='vaisseau_hublot', children=[
        dict(path='vaisseau_hublot', d=HUBLOT, fill='#00000000'),
        rect('vaisseau_ciel', 150, 150, 650, 700, degrade(-275, 100, [0, '#050B14'], [.45, '#0B1A2C'], [.72, '#173A55'], [.87, '#2F7C9C'], [1, '#6FC0D0'])),
        pale('vaisseau_ciel_j', [pale('vaisseau_ciel_b', [tourne('vaisseau_ciel_t', 'vaisseauEtoiles', lambda k: voie(k) + etoiles(k))], 'vaisseauBond', .12)], 'vaisseauSoleil', .5),
        traits, meteore, aurore, disque, navette,
        # l'air de la planete, plus clair au ras de l'horizon
        dict(ellipse='vaisseau_air', position=[CX, CY], size=[2 * (R + 60), 2 * (R + 60)], fill=dict(gradient=dict(type='radial', center=[0, 0], radius=R + 60, stops=[[.955, '#7FD0E0D0'], [.965, '#4FA8C480'], [.982, '#2A6C9040'], [1, '#17405F00']]))),
        D.image('terre'), pale('vaisseau_villes_j', [pale('vaisseau_villes', villes, 'vaisseauBond', 0)], 'vaisseauSoleil', .35),
        ciel('terre-filee', blend='srcOver', opacity=0, bind=dict(opacity='vaisseauBond')),
        mer, aube,
        tourne('vaisseau_nuages', 'vaisseauNuages', nuages),
        bain,
        halo('vaisseau_bond_h', 400, 250, 330, [0, '#5C9CFF50'], [.5, '#4C7CFF24'], [1, '#3C60FF00'], opacity=0, bind=dict(opacity='vaisseauBond')),
        reflets,
        # un reflet de verre, et le verre qui s'assombrit sur le bord
        dict(path='vaisseau_reflet', d='M205 330 C225 250 290 195 360 180 L330 215 C280 240 245 290 236 350 Z', fill='#BFE4F210'),
    ])
    # ---- le jour entre : la cabine s'eclaire de ses propres couleurs, une tache chaude la traverse a l'oppose du soleil
    jour = groupe('vaisseau_jour', [
        D.image('salle', blend='screen', opacity=.5),
        dict(path='vaisseau_jour_b', d=HUBLOT, stroke=dict(color='#FFB868', width=5, feather=7), blend='screen', opacity=.75),
        groupe('vaisseau_tache', [halo('vaisseau_tache_h', 0, 0, 330, [0, '#FFB46A74'], [.45, '#FF8E4A30'], [1, '#FF703000'], scaleY=1.25)], position=[416, 830], bind=dict(x=val('vaisseauSoleilX', 720, 110))),
        halo('vaisseau_jour_h', 400, 470, 430, [0, '#FF9E5830'], [.6, '#FF824018'], [1, '#FF703000'])],
        opacity=0, bind=dict(opacity='vaisseauSoleil'))
    eclair = groupe('vaisseau_bleu', [
        dict(path='vaisseau_bleu_b', d=HUBLOT, stroke=dict(color='#7FB4FF', width=5, feather=8), blend='screen'),
        halo('vaisseau_bleu_h', 400, 400, 520, [0, '#4C8CFF48'], [.55, '#4070FF20'], [1, '#3050FF00'])], opacity=0, bind=dict(opacity='vaisseauBond'))
    lueurs = groupe('vaisseau_lueurs', [
        halo('vaisseau_l1', 68, 400, 120, [0, '#FFD08A60'], [.5, '#FF9A4A1C'], [1, '#FF7A2A00']),
        halo('vaisseau_l2', 108, 500, 130, [0, '#FFC47A66'], [.5, '#FF8A3A20'], [1, '#FF7A2A00']),
        halo('vaisseau_l3', 798, 490, 150, [0, '#FFD08A70'], [.45, '#FF9A4A24'], [1, '#FF7A2A00'])], opacity=.6, bind=dict(opacity='vaisseauLampes'))
    # ---- lampes eteintes : la cabine passe au bleu, le hublot reste
    nuit = groupe('vaisseau_nuit', [dict(path='vaisseau_nuit_p', d='M-10 -10 H842 V1258 H-10 Z ' + HUBLOT, fill=dict(color='#3E587A', evenOdd=True), blend='multiply'),
                                    halo('vaisseau_nuit_h', 402, 780, 330, [0, '#3C86A83C'], [1, '#3C86A800'])],
                  opacity=0, bind=dict(opacity='vaisseauNuit'))
    x, y = CHAINE
    maillons = ' '.join(f'M{x - 1.6} {y + 8 * i} a1.7 1.7 0 1 0 3.4 0 a1.7 1.7 0 1 0 -3.4 0' for i in range(22))
    chaine = groupe('vaisseau_chaine_y', [pivot('vaisseau_chaine', x, y, [
        dict(path='vaisseau_chaine_m', d=maillons, fill='#B99A5C', stroke=dict(color='#2A2112', width=.8)),
        dict(path='vaisseau_chaine_p', d=f'M{x - 5} {y + 178} C{x - 7} {y + 192} {x - 9} {y + 200} {x} {y + 203} C{x + 9} {y + 200} {x + 7} {y + 192} {x + 5} {y + 178} C{x + 3} {y + 174} {x - 3} {y + 174} {x - 5} {y + 178} Z',
             fill=dict(gradient=dict(type='linear', **{'from': [x - 8, 0], 'to': [x + 8, 0]}, stops=[[0, '#8A3327'], [.4, '#D9694F'], [1, '#6E251E']])), stroke=dict(color='#1C100E', width=1.6))],
        bind=dict(rotation='vaisseauChaine'))], bind=dict(y='vaisseauChaineY'))
    ondes = groupe('vaisseau_ondes', [dict(path=f'vaisseau_onde{i}', d=f'M{-7 - 6 * i} {-9 - 5 * i} C{-1 - 4 * i} {-16 - 7 * i} {1 + 4 * i} {-16 - 7 * i} {7 + 6 * i} {-9 - 5 * i}', stroke=dict(color='#FFE0A0', width=2.4, cap='round')) for i in range(3)],
                   position=[738, 470], opacity=0, bind=dict(opacity='vaisseauRadio'))
    for i in range(3):
        tr[f'vaisseau_onde{i}.opacity'] = dict(expr=f'sin(p*tau*8-{i * .9})^2', step='4f')
    D.scene(g, [dehors, D.image('salle'),
                pivot('vaisseau_fougere', 206, 806, [D.image('fougere')], bind=dict(rotation='vaisseauFougere')), D.image('seau'),
                lueurs, nuit, jour, eclair, ondes, chaine],
            'vaisseauEtoiles', 'vaisseauNuages', 'vaisseauMeteore', 'vaisseauMeteoreImage', 'vaisseauMeteoreX', 'vaisseauNavette', 'vaisseauNavetteY', 'vaisseauJet',
            'vaisseauSoleil', 'vaisseauSoleilX', 'vaisseauSoleilY', 'vaisseauEclat', 'vaisseauBond', 'vaisseauTraits', 'vaisseauNuit', 'vaisseauChaine', 'vaisseauChaineY',
            'vaisseauFougere', 'vaisseauRadio', vaisseauLampes=.6)
    D.boucle(g, 'vaisseau_nuit_vive', '10s', tr)
    D.boucle(g, 'vaisseau_aurore_vive', f'{VEILLEE}s', au)
