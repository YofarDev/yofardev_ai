"""Compartiment de train, de jour : paysage qui defile sur six profondeurs, rideaux dessines en cinq etapes, tunnel, menus objets."""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import quand_visible  # noqa: E402

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = json.load(open(os.path.join(ICI, 'train_boites.json')))
W, H = 832, 1248
VX, VY, VX2, VY2 = 201, 187, 598, 704          # la vitre
HORIZON = 589
# largeur d'un tour de chaque bande (stage_life/train_life.dart en deduit les vitesses)
TOURS = dict(trainCiel=462, trainNuages=846, trainCote=1382, trainViaduc=1230, trainRive=2196, trainPoteaux=900)
MUR, NUIT = 572, 2600                          # l'entree du tunnel, puis la longueur noire
TUNNEL = MUR * 2 + NUIT                        # le tunnel entier, une entree a chaque bout
K = 832 / 768                                  # les dessins de rideaux font 768 de large
AXE = 409                                      # le milieu de la fenetre : le rideau droit est le miroir du gauche


def image(nom, x0, y0, x1, y1, id_=None, **k):
    return dict(src=f'assets/train-{nom}.webp', image=id_ or 'train_' + nom.replace('-', '_'),
                position=[round((x0 + x1) / 2, 2), round((y0 + y1) / 2, 2)], size=[round(x1 - x0, 2), round(y1 - y0, 2)], **k)


def pose(nom, **k):
    return image(nom, *B[nom], **k)


def groupe(nom, kids, **k):
    return dict(group=nom, children=kids, **k)


def pivot(nom, x, y, kids, **k):
    return dict(group=nom, position=[x, y], children=[dict(group=nom + '_o', position=[-x, -y], children=kids)], **k)


def val(prop, a, b, lo=0, hi=1):
    return {'from': prop, 'map': [lo, hi, round(a, 4), round(b, 4)]}


def degrade(y0, y1, *stops):
    return dict(gradient=dict(type='linear', **{'from': [0, y0], 'to': [0, y1]}, stops=[list(s) for s in stops]))


def bande(prop, copie):
    """Une bande sans fin : deux copies cote a cote, glissees d'un tour par la valeur (0 a 1) que l'app ecrit."""
    tour = TOURS[prop]
    return groupe(f'{prop}_b', [groupe(f'{prop}_{i}', copie(i), position=[i * tour, 0]) for i in (0, 1)],
                  position=[VX, 0], bind=dict(x=val(prop, VX, VX - tour)))


# ---------------------------------------------------------------- derriere la vitre
def paysage():
    ciel = dict(rect='train_ciel', position=[(VX + VX2) / 2, (VY + HORIZON) / 2], size=[VX2 - VX + 8, HORIZON - VY + 8],
                fill=degrade(-205, 205, [0, '#52A19F'], [.45, '#6BAEA8'], [.75, '#A4C8B9'], [1, '#D2DCC4']))
    mer = dict(rect='train_mer', position=[(VX + VX2) / 2, HORIZON + 60], size=[VX2 - VX + 8, 122],
               fill=degrade(-61, 61, [0, '#5BA3A4'], [.12, '#3A8C97'], [.4, '#126D83'], [1, '#03566F']))
    bas = lambda i: [image('nuages', 0, 452, 462, 557, f'train_nuages_bas{i}', opacity=.55)]
    haut = lambda i: [image('nuages', 0, 236, 846, 429, f'train_nuages{i}')]

    def cote(i):
        return [image('cote', 0, HORIZON - 50, 1382, HORIZON + .5, f'train_cote{i}'),
                image('voilier', 700, HORIZON - 37, 746, HORIZON + 11, f'train_voilier{i}')]

    def viaduc(i):
        return [image('viaduc', -1, 543, 1231, 686, f'train_viaduc{i}')]

    def ilot(i):     # cache le raccord du viaduc
        return [image('ilot', -210, 512, 210, 697, f'train_ilot{i}')]

    def rive(i):
        moitie = TOURS['trainRive'] / 2
        a = lambda j: image('rive', -.5, 520, moitie + .5, 792, f'train_rive{i}{j}')
        return [groupe(f'train_rive{i}_a', [a(0)]), groupe(f'train_rive{i}_b', [a(1)], position=[2 * moitie, 0], scaleX=-1)]

    def poteau(i):
        fils = [dict(path=f'train_fil{i}{j}', d=f'M0 {y} Q450 {y + 78} 900 {y}', stroke=dict(color='#2B3A3FB8', width=1.8)) for j, y in enumerate((236, 262))]
        return fils + [dict(rect=f'train_poteau{i}', position=[0, 480], size=[9, 600], fill='#4A3B30'),
                       dict(rect=f'train_poteau_jour{i}', position=[2.8, 480], size=[2.6, 600], fill='#7A6348'),
                       dict(rect=f'train_traverse{i}', position=[0, 238], size=[56, 6], fill='#43352B'),
                       dict(rect=f'train_traverse_b{i}', position=[0, 264], size=[44, 6], fill='#43352B')]
    # l'ilot depasse de sa copie des deux cotes : une troisieme copie remplit la gauche
    v = bande('trainViaduc', viaduc)
    v['children'] += [groupe(f'trainViaduc_i{i}', ilot(i), position=[i * TOURS['trainViaduc'], 0]) for i in (0, 1)]
    return [ciel, bande('trainCiel', bas), bande('trainNuages', haut), mer, *reflets(), bande('trainCote', cote), v, bande('trainRive', rive), bande('trainPoteaux', poteau)]


def reflets():
    rnd = random.Random(4)
    return [dict(rect=f'train_reflet{i}', position=[round(VX + 14 + (i * 53) % 372 + rnd.uniform(-8, 8), 1), round(HORIZON + 5 + 34 * (i / 13) ** 1.3, 1)],
                 size=[round(rnd.uniform(9, 24) * (1 + i / 13), 1), round(1.3 + i / 13, 1)], radius=1, fill='#E6EDD0', opacity=.1) for i in range(14)]


def tunnel():
    entree = lambda j: image('portail', 0, 180, MUR, 713, f'train_portail{j}')
    noir = dict(rect='train_nuit', position=[MUR + NUIT / 2, 445], size=[NUIT + 4, 540], fill='#141118')
    dedans = []
    for i in range(13):          # les joints de la paroi, a peine visibles
        dedans.append(dict(rect=f'train_joint{i}', position=[MUR + 90 + i * 200, 445], size=[7, 540], fill='#1F1A22'))
    dedans.append(dict(rect='train_cable', position=[MUR + NUIT / 2, 402], size=[NUIT, 5], fill='#26202A'))
    for i in range(3):           # une lampe de service de loin en loin : une lueur douce, jamais un eclair
        x = MUR + 420 + i * 880
        dedans.append(dict(ellipse=f'train_lueur{i}', position=[x, 330], size=[420, 420],
                           fill=dict(gradient=dict(type='radial', center=[0, 0], radius=210, stops=[[0, '#E8A65A66'], [.25, '#C9803C33'], [1, '#C9803C00']]))))
        dedans.append(dict(rect=f'train_lampe{i}', position=[x, 330], size=[26, 12], radius=5, fill='#F0C27E'))
    sortie = groupe('train_sortie', [entree(1)], position=[TUNNEL, 0], scaleX=-1)
    return groupe('train_tunnel', [noir, *dedans, entree(0), sortie], position=[VX2 + 4, 0], bind=dict(x=val('trainTunnel', VX2 + 4, VX - 4 - TUNNEL)))


def fenetre():
    cadre = dict(rect='train_vitre', position=[(VX + VX2) / 2, (VY + VY2) / 2], size=[VX2 - VX + 4, VY2 - VY + 4], radius=48, fill='#52A19F')
    glace = dict(path='train_glace', d='M250 187 L330 187 L214 460 L201 460 L201 302 Z M352 187 L372 187 L236 508 L222 508 Z', fill='#FFFFFF12')
    # dans le tunnel, la vitre rend la lampe du plafond
    lampe = dict(ellipse='train_lampe_reflet', position=[470, 250], size=[300, 300], scaleY=.6, opacity=0, bind=dict(opacity=val('trainNoir', 0, .8)),
                 fill=dict(gradient=dict(type='radial', center=[0, 0], radius=150, stops=[[0, '#FFD9A03C'], [.4, '#FFC98020'], [1, '#FFC98000']])))
    return [cadre, dict(group='train_dehors', clip='train_vitre', children=[*paysage(), tunnel(), lampe, glace])]


# ---------------------------------------------------------------- dedans
def rideaux():
    def dessin(n):
        x0, y0, x1, y1 = B[f'rideau-{n}']
        a, b, c = (60 + x0) * K, (60 + x1) * K, (y1 - y0) * K
        m = dict(mesh=[3, 6]) if n == 4 else {}
        un = lambda j: image(f'rideau-{n}', a, 143, b, 143 + c, f'train_rideau{n}{j}', **m)
        if n < 4:
            return groupe(f'train_r{n}', [un('g'), groupe(f'train_r{n}_m', [un('d')], position=[2 * AXE, 0], scaleX=-1)])
        # sous le tunnel, le meme tissu sans soleil par-dessus
        ombre = lambda j: image('rideau-5', a, 143, b, 143 + c, f'train_rideau5{j}', **m)
        return groupe('train_r4', [
            un('g'), groupe('train_r4_m', [un('d')], position=[2 * AXE, 0], scaleX=-1),
            groupe('train_r5', [ombre('g'), groupe('train_r5_m', [ombre('d')], position=[2 * AXE, 0], scaleX=-1)], opacity=0, bind=dict(opacity='trainNoir'))])
    ouverts = groupe('train_r0', [pose('rideau-g', mesh=[3, 9]), pose('rideau-d', mesh=[3, 9])])
    return dict(solo='train_rideaux', active='train_r0', bind=dict(active='trainRideau'), children=[ouverts, *[dessin(n) for n in (1, 2, 3, 4)]])


def objets():
    def deux(n, x, y):
        return pivot(f'train_{n}_b', x, y, [pose(n), pose(n + '-ombre', opacity=0, bind=dict(opacity=val('trainJour', 1, 0)))])
    return [deux('sac', 710, 664), deux('thermos', 700, 872), deux('oranges', 750, 884)]


POUSSIERES = 9


def poussieres():
    rnd = random.Random(11)
    k = [dict(ellipse=f'train_poussiere{i}', position=[round(rnd.uniform(235, 640)), round(rnd.uniform(620, 960))], size=[s, s], fill='#FFF3CF', opacity=0)
         for i in range(POUSSIERES) for s in [round(rnd.uniform(2.4, 4.2), 1)]]
    return groupe('train_poussieres', k, bind=dict(opacity='trainJour'))


def obscurite():
    return dict(rect='train_noir', position=[W / 2, H / 2], size=[W + 80, H + 80], blend='multiply', opacity=0, bind=dict(opacity='trainNoir'),
                fill=dict(gradient=dict(type='radial', center=[0, -430], radius=1050, stops=[[0, '#B99A78'], [.35, '#8E7A6E'], [.7, '#5F5663'], [1, '#474356']])))


# ---------------------------------------------------------------- mouvements
def roulis(fort):
    """Ce que le train secoue : bas des rideaux, thermos, oranges. Tout part et revient a la pose peinte."""
    T, tr = 6, {}
    a = 1.0 if fort else .0
    onde = lambda n, ph: f'(sin(p*tau*{n}+{ph})-sin({ph}))'
    for i, n in enumerate(('train_rideau_g', 'train_rideau_d')):
        # tenu par la tringle et par l'embrasse (v = .66) : le haut gonfle a peine, le bas balance
        poids = f'(max(0,v-.68)*3.2)^1.3*{2.6 * a:.2f}'
        haut = f'max(0,sin(min(v,.66)/.66*pi))*{.9 * a:.2f}'
        tr[f'{n}.mesh'] = dict(expr=[f'x+{poids}*({onde(2, i * 1.3)}+.4*{onde(5, 2 + i)})+{haut}*{onde(3, i)}', 'y'], step='4f')
    for i, n in enumerate(('train_rideau4g', 'train_rideau4d')):
        tr[f'{n}.mesh'] = dict(expr=[f'x+v^1.6*{2.4 * a:.2f}*(sin(p*tau*2+u*2+{i})-sin(u*2+{i}))', f'y+v^2*{.8 * a:.2f}*(sin(p*tau*3+u*5+{i})-sin(u*5+{i}))'], step='4f')
    for n, amp, k, ph in (('train_thermos_b', .42, 7, 0), ('train_oranges_b', .5, 5, 1), ('train_sac_b', .3, 4, 2)):
        tr[f'{n}.rotation'] = dict(expr=f'{amp * a}*(sin(p*tau*{k}+{ph})*(.6+.4*sin(p*tau*2))-sin({ph})*.6)', step='4f')
    return dict(duration=f'{T}s', loop=True, tracks=tr)


def poussieres_qui_flottent(places):
    T, tr, rnd = 26, {}, random.Random(5)
    for i, (x, y) in enumerate(places):
        ph, dx, dy = rnd.uniform(0, 1), rnd.uniform(16, 34), rnd.uniform(14, 30)
        c = rnd.choice((1, 2))
        tr[f'train_poussiere{i}.x'] = dict(expr=f'{x}+{dx:.1f}*sin(p*tau*{c}+{ph * 6.28:.2f})', step='12f')
        tr[f'train_poussiere{i}.y'] = dict(expr=f'{y}+{dy:.1f}*cos(p*tau+{ph * 6.28:.2f})', step='12f')
        tr[f'train_poussiere{i}.opacity'] = dict(expr=f'.62*max(0,sin(p*tau*{c + 1}+{ph * 9:.2f}))^1.5', step='12f')
    return dict(duration=f'{T}s', loop=True, tracks=tr)


def reflets_qui_scintillent():
    tr = {f'train_reflet{i}.opacity': dict(expr=f'.06+.5*max(0,sin(p*tau*{2 + i % 3}+{i * 2.4:.2f}))^3', step='6f') for i in range(14)}
    return dict(duration='9s', loop=True, tracks=tr)


def applique(g):
    num = g['num']
    grains = poussieres()
    ombre = pose('veil', blend='multiply', opacity=0, bind=dict(opacity=val('trainJour', 1, 0)))
    decor = groupe('sc_train', [*fenetre(), pose('interieur'), ombre, rideaux(), *objets(), grains, obscurite()], opacity=0, bind=dict(opacity='bgTrain'))
    g['cherche']('back')['children'].append(decor)
    g['anims']['train_calme'], g['anims']['train_roule'] = roulis(False), roulis(True)
    g['anims']['train_reflets'] = reflets_qui_scintillent()
    g['anims']['train_grains'] = poussieres_qui_flottent([k['position'] for k in grains['children']])
    quand_visible(g, 'TrainRoulis', 'bgTrain', dict(blend='trainSecousse', animations=dict(train_calme=0, train_roule=1)), g['anims']['train_calme']['tracks'])
    for couche, nom in (('TrainReflets', 'train_reflets'), ('TrainGrains', 'train_grains')):
        quand_visible(g, couche, 'bgTrain', nom, g['anims'][nom]['tracks'])
    g['vm'].update(bgTrain=num(0), trainRideau=num(0), trainJour=num(1), trainTunnel=num(0), trainNoir=num(0), trainSecousse=num(0), **{k: num(0) for k in TOURS})
