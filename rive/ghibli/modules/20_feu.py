"""Le feu : flamme calculee puis tracee image par image (feu3_prep.py -> feu3.json), le Dart choisit l'image, la hauteur et le penchant ;
lueurs au sol / buches / pierres / tente, etincelles etirees par leur vitesse, et bord d'ombre / lisere de l'avatar qui bougent."""
import json
import math
import os
import random
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import quand_visible  # noqa: E402

BASE = (656, 934)
NE = 16   # etincelles (positions donnees par le Dart)
# ombre et lisere de l'avatar : deplacement maximal, en unites du plan de travail
OMBRE_X, OMBRE_Y, LISERE = 7.0, 5.0, 4.0


def poly(pts):
    return 'M' + ' L'.join(f'{x:g} {y:g}' for x, y in pts) + ' Z'


def degrade(y0, y1, *stops):
    return dict(gradient=dict(type='linear', **{'from': [0, y0], 'to': [0, y1]}, stops=[list(s) for s in stops]))


def dessin(i, im):
    """Une image de la flamme : halo colle a la forme, lisere rouge, trois aplats dont la teinte monte."""
    n, (a, b, c) = f'feu_i{i}', im['d']
    k = [dict(path=n + 'a', d=a, fills=[dict(color='#FF4A18B0', feather=46), degrade(0, -330, [0, '#F6A63A'], [.45, '#F2902C'], [1, '#DE5A1C'])],
              stroke=dict(color='#C23C16', width=2.2, join='round'))]
    if b: k.append(dict(path=n + 'b', d=b, fill=degrade(0, -260, [0, '#FFD479'], [.5, '#FBC254'], [1, '#F6A23A'])))
    if c: k.append(dict(path=n + 'c', d=c, fill=degrade(0, -200, [0, '#FFF6D2'], [.6, '#FEEDB8'], [1, '#FFD987'])))
    return dict(group=n, children=k)


def decor(g):
    num = g['num']
    cherche, anims = g['cherche'], g['anims']
    vm = g['vm']
    images = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'feu3.json')))
    Z = lambda pts: [(450 + x / 4, 800 + y / 4) for x, y in pts]

    def image(n, box):
        a, b, c, d = box
        return dict(image=n.replace('-', '_'), src=f'assets/{n}.webp', position=[(a + c) / 2, (b + d) / 2], size=[c - a, d - b])

    def lueur(n, x, y, r, ry, stops, bind):
        return dict(group=n, position=[x, y], scale=[1, ry], bind=bind, children=[
            dict(ellipse=n + '_e', size=[2 * r, 2 * r], blend='screen',
                 fill=dict(gradient=dict(type='radial', center=[0, 0], radius=r, stops=stops)))])

    enfants = [image('feu2-fond', (540, 600, 784, 980)),
               lueur('feu_halo', 658, 830, 340, .96, [[0, '#FF9A4050'], [.4, '#FF70202A'], [1, '#FF600000']], dict(opacity='fire')),
               lueur('feu_sol', 650, 968, 360, .30, [[0, '#FFA44890'], [.45, '#FF822848'], [1, '#FF700800']],
                     dict(opacity='feu_sol', scaleX={'from': 'feu_sol', 'map': [0, 1, .82, 1.14]})),
               dict(path='feu_tente', d=poly([(226, 646), (331, 872), (327, 914), (102, 939), (94, 892)]), blend='screen',
                    bind=dict(opacity='feu_sol'),
                    fill=dict(gradient=dict(type='radial', center=[370, 880], radius=290, stops=[[0, '#FF9A4060'], [.55, '#FF8A3030'], [1, '#FF800000']]))),
               dict(ellipse='feu_lit', position=[657, 931], size=[124, 36], fill='#B8420E')]

    # la flamme : une image a la fois. Penchant + hauteur = rotation, echelle, rotation (le Dart decompose) : le pied ne glisse pas.
    enfants.append(dict(group='feu_ra', position=list(BASE), bind=dict(rotation='feu_ra'), children=[
        dict(group='feu_s', bind=dict(scaleX='feu_sx', scaleY='feu_sy'), children=[
            dict(group='feu_rb', bind=dict(rotation='feu_rb'), children=[
                dict(solo='feu_dessins', active='feu_i0', bind=dict(active='feu_image'), children=[dessin(i, im) for i, im in enumerate(images)])])])]))
    # lit de braises, devant le pied des flammes
    enfants.append(dict(ellipse='feu_braises', position=[657, 936], size=[150, 62],
                        fill=dict(gradient=dict(type='radial', center=[0, 6], radius=66, stops=[[0, '#E8420CF0'], [.5, '#F0641CB0'], [1, '#FF8A2A00']]))))
    enfants.append(image('feu2-avant', (462, 862, 836, 1004)))
    # tranche des buches et dessus des pierres tournes vers le feu
    buches = [[(772, 312), (800, 280), (832, 279), (866, 318), (866, 346), (800, 456), (726, 582), (690, 582), (790, 420), (830, 330)],
              [(860, 284), (898, 257), (912, 290), (930, 350), (1010, 480), (1062, 590), (1004, 590), (956, 502), (876, 352)],
              [(808, 424), (832, 400), (876, 399), (890, 430), (886, 442), (850, 424), (822, 446)]]
    enfants.append(dict(path='feu_buches', d=' '.join(poly(Z(p)) for p in buches), blend='screen', bind=dict(opacity='feu_sol'),
                        fill=dict(gradient=dict(type='radial', center=[664, 900], radius=62, stops=[[0, '#FF8A30A0'], [1, '#FF501800']]))))
    hauts = [[(340, 590), (500, 572), (700, 585), (800, 632), (792, 678), (690, 640), (510, 622), (332, 640)],
             [(820, 640), (872, 594), (1000, 588), (1158, 595), (1216, 642), (1060, 636), (900, 646), (822, 690)],
             [(1176, 590), (1280, 542), (1420, 545), (1486, 572), (1372, 588), (1296, 646), (1226, 638)],
             [(100, 520), (150, 494), (290, 502), (384, 566), (330, 586), (262, 556), (180, 528)],
             [(180, 462), (282, 442), (368, 458), (394, 484), (300, 474), (216, 478)]]
    enfants.append(dict(group='feu_pierres', bind=dict(opacity='feu_sol'), children=[
        dict(path='feu_pierre', d=' '.join(poly(Z(p)) for p in hauts), blend='screen', fill='#FF8A3A66')]))
    # etincelles : une goutte de lumiere, etiree et tournee par sa vitesse
    for i in range(NE):
        s = [3.4, 2.6, 4.2, 2.4][i % 4]
        enfants.append(dict(group=f'feu_e{i}', position=[0, 0], opacity=0,
                            bind=dict(x=f'feu_e{i}x', y=f'feu_e{i}y', rotation=f'feu_e{i}r', scaleY=f'feu_e{i}l', opacity=f'feu_e{i}o'),
                            children=[dict(ellipse=f'feu_e{i}h', size=[s * 4.2, s * 4.2], fill=dict(gradient=dict(type='radial', center=[0, 0], radius=s * 2.1, stops=[[0, '#FF7A2890'], [1, '#FF500000']]))),
                                      dict(ellipse=f'feu_e{i}c', size=[s, s], fill=['#FFE9B0', '#FFC46A', '#FFF3CF'][i % 3])]))

    # gerbes (on remue les braises) : points qui montent peu et se balancent
    def gerbe(L, seed, n=22):
        rd = random.Random(seed)
        kids, tr = [], {}
        for i in range(n):
            k = f'br{L}{i}'
            x, y, s = rd.uniform(618, 700), rd.uniform(880, 922), rd.choice([3.2, 4.2, 5.4])
            kids.append(dict(ellipse=k, position=[round(x, 1), round(y, 1)], size=[s, s], opacity=0,
                             fill=rd.choice(['#FFC27A', '#FF9A4A', '#FFE0A0', '#FF7E3A'])))
            d = rd.uniform(0, .16)
            f = rd.uniform(.55, 1 - d)
            H, dx, sw, ph = rd.uniform(110, 340), rd.gauss(0, 46), rd.uniform(8, 22), rd.uniform(0, 6.28)
            u = f'min(1,max(0,(p-{d:.3f})/{f:.3f}))'
            e = f'(1-(1-{u})^2.2)'
            tr[k + '.y'] = dict(expr=f'{y:.1f}-{H:.0f}*{e}', step='3f')
            tr[k + '.x'] = dict(expr=f'{x:.1f}+{dx:.1f}*{e}+{sw:.1f}*{u}*sin({u}*11+{ph:.2f})', step='3f')
            tr[k + '.opacity'] = dict(expr=f'min(1,{u}*14)*(1-{u})^0.8', step='3f')
        return dict(group='gerbe' + L, children=kids), tr
    for L, seed in (('A', 4), ('B', 11)):
        G, T = gerbe(L, seed)
        enfants.append(G)
        anims['gerbe' + L] = dict(duration='1.7s', tracks=T)

    cherche('a_feu')['children'] = enfants

    # la flamme ne depend plus d'une animation : cette boucle ne garde que l'atre du refuge
    foyer = {'foyer.mesh': anims['fire']['tracks']['foyer.mesh']}
    anims.pop('fire_low')
    anims['fire'] = dict(duration='4s', loop=True, tracks=foyer)
    g['couches'].remove(g['couche']('Fire'))
    quand_visible(g, 'Fire', 'bgRefuge', 'fire', foyer)

    vm.update(feuX=num(0), feuY=num(0), feu_sol=num(.6), feu_image=num(0), feu_ra=num(0), feu_rb=num(0), feu_sx=num(1), feu_sy=num(1))
    for i in range(NE):
        vm.update({f'feu_e{i}x': num(656), f'feu_e{i}y': num(800), f'feu_e{i}o': num(0), f'feu_e{i}r': num(0), f'feu_e{i}l': num(1)})


def points(d):
    return [(float(a), float(b)) for a, b in re.findall(r'[ML]([-\d.e]+) ([-\d.e]+)', d)]


def distances(d_sil, pts):
    """distance de chaque point au contour de la silhouette."""
    A, B = [], []
    for sous in d_sil.split('Z'):
        P = points(sous)
        for i in range(len(P)):
            A.append(P[i])
            B.append(P[(i + 1) % len(P)])
    A, B = np.array(A), np.array(B)
    u = B - A
    n2 = np.maximum((u * u).sum(1), 1e-9)
    out = []
    for p in pts:
        t = np.clip(((np.array(p) - A) * u).sum(1) / n2, 0, 1)
        out.append(float(np.hypot(*(A + u * t[:, None] - p).T).min()))
    return out


def lumiere(g):
    """Le bord interieur de l'ombre et du lisere glisse vers un os double ; le bord sur la silhouette ne bouge pas."""
    nodes = g['nodes']
    groupes = {}

    def parcours(ns):
        for n in ns:
            nom = n.get('group', '')
            if nom in ('li_face', 'li_hair', 'li_ears', 'li_hoodie', 'li_wave_body'):
                groupes[nom] = n
            if 'bone' in n:
                groupes['os:' + n['bone']] = n
            parcours(n.get('children', []))
    parcours(nodes)

    liens = dict(
        o=dict(x={'from': 'feuX', 'map': [-1, 1, -OMBRE_X, OMBRE_X]}, y={'from': 'feuY', 'map': [-1, 1, OMBRE_Y, -OMBRE_Y]}),
        r=dict(x={'from': 'feuY', 'map': [-1, 1, LISERE, -LISERE]}))
    faits = set()

    def double(parent, b, genre):
        """os `feu_<genre>_<b>` : suit `parent` et se decale avec le feu."""
        nom = f'feu_{genre}_{b}'
        if nom not in faits:
            faits.add(nom)
            parent.setdefault('children', []).append(dict(group=nom + '_g', bind=liens[genre], children=[dict(bone=nom, length=10)]))
        return nom

    total = 0
    for nom, grp in list(groupes.items()):
        if nom.startswith('os:'):
            continue
        sils = {q['path'][4:]: q['d'] for q in grp['children'] if q.get('path', '').startswith('lit_')}
        for q in grp['children']:
            chemin = q.get('path', '')
            if chemin.startswith('sh_'):
                suite, genre, amp = chemin[3:], 'o', math.hypot(OMBRE_X, OMBRE_Y)
            elif chemin.startswith('rim_'):
                suite, genre, amp = chemin[4:], 'r', LISERE
            elif chemin.startswith('peau_'):
                suite, genre, amp = chemin[5:], 'o', math.hypot(OMBRE_X, OMBRE_Y)
            else:
                continue
            pts = points(q['d'])
            ks = [min(1.0, max(0.0, d - 1.2) / amp) for d in distances(sils[suite], pts)]
            total += sum(k > .05 for k in ks)
            if 'skin' in q:
                sk = q['skin']
                poids = []
                for w, k in zip(sk['weights'], ks):
                    w = dict(w)
                    if k > .02:
                        if len(w) == 4:
                            w.pop(min(w, key=w.get))
                            s = sum(w.values())
                            w = {b: v / s for b, v in w.items()}
                        dom = max(w, key=w.get)
                        part = min(k, w[dom])
                        nb = double(groupes['os:' + dom], dom, genre)
                        w[dom] -= part
                        w[nb] = part
                        w = {b: round(v, 3) for b, v in w.items() if v > .004}
                    poids.append(w)
                noms = list(sk['bones'])
                for w in poids:
                    noms += [b for b in w if b not in noms]
                q['skin'] = dict(bones=noms, weights=poids)
            else:
                fixe = f'feu_fixe_{nom}'
                if fixe not in faits:
                    faits.add(fixe)
                    grp['children'].append(dict(bone=fixe, position=[0, 0], length=10))
                mob = double(grp, nom, genre)
                q['skin'] = dict(bones=[fixe, mob], weights=[{b: round(v, 3) for b, v in ((fixe, 1 - k), (mob, k)) if v > .004} for k in ks])
    print('feu : sommets mobiles sur l\'avatar', total)


def applique(g):
    decor(g)
    lumiere(g)
