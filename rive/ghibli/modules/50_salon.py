"""Salon la nuit : ciel a nuages, chat, lierre et plantes au vent, lampe qui s'eteint, et un second jeu de lumiere (de gauche) sur l'avatar."""
import copy
import json
import math
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import quand_visible  # noqa: E402

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = json.load(open(os.path.join(ICI, 'salon_boites.json')))
W, H = 832, 1248
# le decor est dessine plus grand que l'ecran : cette echelle fait entrer la lampe et le chat dans le cadre d'un telephone
ECHELLE, OX, OY = .77, 126, 214
PERIODE = 420          # largeur d'un tour de nuages
TOUR = 2100            # s : 5 tours pour les gros nuages (1 unite/s), 3 pour les bas
FENETRES = [(317, 633, 3, 9), (331, 633, 3, 10), (368, 633, 4, 9), (472, 641, 3, 10), (498, 640, 4, 12), (330, 662, 4, 7)]
# chat : chaine d'os de la queue, de la base (a droite) au bout (a gauche), en unites du plan de travail
QUEUE = [(794, 728), (764, 750), (734, 752), (704, 744)]


def image(nom, box=None, dx=0, dy=0, **k):
    a, b, c, d = box or B[nom]
    k.setdefault('image', 'salon_' + nom.replace('-', '_'))
    return dict(src=f'assets/salon-{nom}.webp', position=[(a + c) / 2 - dx, (b + d) / 2 - dy], size=[c - a, d - b], **k)


def groupe(nom, kids, **k):
    return dict(group=nom, children=kids, **k)


def pivot(nom, x, y, kids, **k):
    """Groupe qui tourne ou s'ecrase autour de (x, y) ; ses enfants sont donnes en coordonnees du plan."""
    return dict(group=nom, position=[x, y], children=[dict(group=nom + '_o', position=[-x, -y], children=kids)], **k)


def val(prop, a, b, lo=0, hi=1):
    return {'from': prop, 'map': [lo, hi, round(a, 4), round(b, 4)]}


# ---------------------------------------------------------------- decor
def ciel_et_nuages():
    gros = [image('nuage-gros', dx=-i * PERIODE, image=f'salon_ng{i}') for i in (-1, 0, 1)]
    bas = [image('nuage-bas', dx=-i * PERIODE, image=f'salon_nb{i}') for i in (-1, 0, 1)]
    return [image('ciel'), groupe('salon_nuages_bas', bas), groupe('salon_nuages_gros', gros)]


def fenetres_de_ville():
    src = Image.open(os.path.join(ICI, 'ref/salon-large.webp')).convert('RGB')
    out = []
    for i, (x, y, w, h) in enumerate(FENETRES):      # un volet sombre, de la couleur du mur autour
        px = [src.getpixel((u + OX, v + OY)) for u in (x - 2, x + w + 1) for v in range(y, y + h)]
        col = '#%02X%02X%02X' % tuple(sorted(c[i_] for c in px)[len(px) // 3] for i_ in range(3))
        out.append(dict(rect=f'salon_volet{i}', position=[x + w / 2, y + h / 2], size=[w + 1.6, h + 1.6], radius=.8,
                        fill=col, opacity=0, bind=dict(opacity=f'salonFen{i}')))
    return out


def chat():
    os_ = None
    angles = [math.atan2(b[1] - a[1], b[0] - a[0]) for a, b in zip(QUEUE, QUEUE[1:])]
    for i in (2, 1, 0):
        base = angles[i] - (angles[i - 1] if i else 0)
        base = (base + math.pi) % (2 * math.pi) - math.pi
        n = dict(bone=f'salon_q{i}', length=round(math.dist(QUEUE[i], QUEUE[i + 1]), 2), rotation=round(math.degrees(base), 3),
                 bind=dict(rotation=val(f'salonQueue{i}', base - .35, base + .35, -1, 1)))
        if i == 0:
            n['position'] = list(QUEUE[0])
        if os_:
            n['children'] = [os_]
        os_ = n
    queue = image('chat-queue', mesh=[12, 5])
    queue['skin'] = dict(bones=['salon_q0', 'salon_q1', 'salon_q2'], weights=dict(falloff=5, maxBones=2))
    corps = pivot('salon_corps', 720, 748, [image('chat-corps')],
                  bind=dict(scaleY=val('salonChatSouffle', 1, 1.034), scaleX=val('salonChatSouffle', 1, 1.006)))
    # tete : se leve et se redresse autour du cou
    yeux = []
    for k, (x, y) in enumerate(((654.4, 711.4), (672.2, 710.4))):
        yeux.append(groupe(f'salon_paup{k}', [dict(ellipse=f'salon_paupiere{k}', position=[0, 4], size=[9.6, 7.8], fill='#C88F5E')],
                           position=[x, y - 4], scaleY=0, bind=dict(scaleY='salonChatYeux')))
        yeux.append(dict(path=f'salon_cil{k}', d=f'M{x - 4.6} {y} Q{x} {y + 3.2} {x + 4.6} {y - .4}', opacity=0, bind=dict(opacity='salonChatClos'),
                         stroke=dict(color='#3A2014', width=1.7, cap='round')))
    oreille = pivot('salon_oreille', 682, 694, [image('chat-oreille')], bind=dict(rotation=val('salonChatOreille', 0, -.32)))
    tete = dict(group='salon_tete', position=[690, 724], bind=dict(y=val('salonChatTete', 724, 718.5), rotation=val('salonChatTete', 0, .11)),
                children=[dict(group='salon_tete_o', position=[-690, -724], children=[oreille, image('chat-tete'), *yeux])])
    return [corps, tete, groupe('salon_queue', [os_, queue])]


PLANTES = dict(lierre_d=('haut', 0.0), lierre_g=('haut', 2.2), plante_a=('bas', 1.1), plante_b=('bas', 3.0), plante_c=('bas', 4.4), plante_d=('bas', 5.3))


def plantes():
    return [image(n.replace('_', '-'), mesh=[3, 8] if n.startswith('lierre') else [4, 4]) for n in PLANTES]


def au_vent(fort):
    tr = {}
    for n, (tenue, ph) in PLANTES.items():
        x0, y0, x1, y1 = B[n.replace('_', '-')]
        # le mesh se compte en pixels de l'image (ici 1 pixel = 1 unite)
        poids = 'v^1.4' if tenue == 'haut' else 'max(0,1-v)^1.6'
        amp = (3.6 if tenue == 'haut' else 3.0) if fort else (1.1 if tenue == 'haut' else .8)
        n1 = 3 if fort else 1
        onde = f'(sin(p*tau*{n1}+{ph}-v*3)-sin({ph}-v*3))'
        frisson = 1.1 if fort else .25
        tr[f'salon_{n}.mesh'] = dict(expr=[f'x+{poids}*({amp}*{onde}+{frisson}*(sin(p*tau*7+v*19+u*7+{ph})-sin(v*19+u*7+{ph})))',
                                          f'y+{poids}*{frisson * .7:.2f}*(sin(p*tau*5+u*13+v*11+{ph})-sin(u*13+v*11+{ph}))'], step='5f')
    return dict(duration='6s', loop=True, tracks=tr)


def nuit_et_lampe():
    halo = dict(ellipse='salon_halo', position=[74, 566], size=[560, 560], blend='screen', opacity=0, bind=dict(opacity='salonHalo'),
                fill=dict(gradient=dict(type='radial', center=[0, 0], radius=280, stops=[[0, '#FFD08A60'], [.3, '#FFB45A34'], [.65, '#FF9A3A14'], [1, '#FF8A2000']])))
    voile = image('nuit', blend='multiply', opacity=0, bind=dict(opacity=val('salonLampe', 1, 0)))
    return [voile, halo]


def nuages_qui_glissent():
    def scie(tours):
        keys = [[0, 0]]
        for i in range(tours):
            f = round((i + 1) * TOUR / tours * 60)
            keys.append([f'{f}f', -PERIODE, 'linear'])
            if i < tours - 1:
                keys.append([f'{f + 1}f', 0, 'hold'])
        return keys
    return dict(duration=f'{TOUR}s', loop=True, tracks={'salon_nuages_gros.x': scie(5), 'salon_nuages_bas.x': scie(3)})


# ---------------------------------------------------------------- lumiere de gauche sur l'avatar
def lumiere_de_gauche(g):
    LG = json.load(open(os.path.join(ICI, 'light_gauche.json')))
    PV = g['PV']
    for k in ('sil', 'shade', 'rim'):
        LG['arm-fore'][k] = [[[x - PV[0], y - PV[1]] for x, y in p] for p in LG['arm-fore'][k]]
    tint, G_, sk = g['tint'], g['G_'], g['sk']
    droite = g['LT']
    g['LT'] = LG
    try:
        bones = g['MESH']['skin']['bones']
        FT = tint('face-base', fn=g['wface'], bones=bones)
        i = next(i for i, q in enumerate(FT) if q['path'].startswith('sh_'))
        q = copy.deepcopy(FT[i])
        q.pop('bind')
        q.update(path='peau_face_base', fill='#CFC9BE')
        FT.insert(i, q)

        def corps(n):
            k = tint(n)
            for q in k:
                q['position'] = [0, -1248]
            return k
        jeux = dict(li_ears=tint('ear-l') + tint('ear-r'), li_face=FT, li_hair=tint('face-hair', fn=g['whair'], bones=g['BN']),
                    li_hoodie=corps('hoodie'), li_wave_body=corps('wave-body'),
                    li_upper=tint('arm-upper', fn=g['wup'], bones=['ep_fixe', 'up_b']), li_fore=tint('arm-fore', skin=sk),
                    **{f'li_d{k}': tint(f'arm-d{k}') for k in range(3)})
    finally:
        g['LT'] = droite

    faits = set()

    def parcourt(ns):
        for i, n in enumerate(ns):
            nom = n.get('group')
            if nom in jeux:
                for q in jeux[nom]:
                    q['path'] = 'salon_' + q['path']
                gauche = G_('salon_' + nom, jeux[nom])
                ns[i] = groupe('salon_paire_' + nom, [
                    groupe('salon_dr_' + nom, [n], bind=dict(opacity=val('lumiereGauche', 1, 0))),
                    groupe('salon_ga_' + nom, [gauche], opacity=0, bind=dict(opacity='lumiereGauche'))])
                faits.add(nom)
            else:
                parcourt(n.get('children', []))
    parcourt(g['nodes'])
    assert faits == set(jeux), set(jeux) - faits


def applique(g):
    num = g['num']
    piece = groupe('salon_piece', [*ciel_et_nuages(), image('avant'), *fenetres_de_ville(), *chat(), *plantes(), *nuit_et_lampe()],
                   position=[OX * ECHELLE, OY * ECHELLE], scaleX=ECHELLE, scaleY=ECHELLE)
    decor = groupe('sc_salon', [piece],
                   opacity=0, bind=dict(opacity='bgSalon'))
    g['cherche']('back')['children'].append(decor)
    lumiere_de_gauche(g)
    g['anims']['salon_nuages'] = nuages_qui_glissent()
    g['anims']['salon_calme'] = au_vent(False)
    g['anims']['salon_rafale'] = au_vent(True)
    quand_visible(g, 'SalonNuages', 'bgSalon', 'salon_nuages', g['anims']['salon_nuages']['tracks'])
    quand_visible(g, 'SalonVent', 'bgSalon', dict(blend='vent', animations=dict(salon_calme=0, salon_rafale=1)), g['anims']['salon_calme']['tracks'])
    g['vm'].update(bgSalon=num(0), lumiereGauche=num(0), salonLampe=num(1), salonHalo=num(.3), salonChatSouffle=num(0), salonChatTete=num(0),
                   salonChatYeux=num(.35), salonChatClos=num(0), salonChatOreille=num(0),
                   **{f'salonQueue{i}': num(0) for i in range(3)}, **{f'salonFen{i}': num(0) for i in range(len(FENETRES))})
