"""Tenues : Batman, RoboCop et la Singularite (dessins decoupes par tenues_prep.py -> tenues.json).

Chaque tenue vit dans des `solo` : seul l'enfant montre est calcule, les autres ne coutent rien.
- tenue_corps : 0 = sweat, 1 = Batman, 2 = RoboCop. Le visage et la bouche animes restent, casque et masque se posent dessus.
- tenue_espace : 0 ou 1. La Singularite garde le corps d'origine (bras, cheveux, salut) ; le Dart passe les couleurs de
  lumiere au violet, ce module ajoute par-dessus la nebuleuse, le contour, les yeux et la bouche.
Tout ce qui bouge vient du Dart (costume_life.dart) : aucune animation ici.
"""
import copy
import json
import math
import random

PROF_CASQUE = 82                 # profondeur du devant du casque (le visage est a 72)
BALAYAGE = 66                    # course du voyant de RoboCop
ROSE, ROSE_CLAIR, ROUGE = '#FF5AE6', '#FFB4F6', '#FF1E1E'


def applique(g):
    char, head, vm, num, B, LT = g['char'], g['head'], g['vm'], g['num'], g['B'], g['LT']
    cherche, ss, HX, HY, FX = g['cherche'], g['ss'], g['HX'], g['HY'], g['FX']
    weights, d_of, BN, anims, mouth_g = g['weights'], g['d_of'], g['BN'], g['anims'], g['mouth_g']
    PX, PY, O = g['PX'], g['PY'], g['O']
    T = json.load(open(O + 'tenues.json'))
    vm.update({k: num(d) for k, d in dict(
        tenue_corps=0, tenue_espace=0, tenue_visage=1, tenue_voix=0,
        tenue_balayage=0, tenue_voyant=1, tenue_reflet=-1, tenue_bras_g=0, tenue_bras_d=0,
        tenue_cape_g=0, tenue_cape_d=0,
        tenue_halo=.7, tenue_derive_x=0, tenue_derive_y=0, tenue_etoiles0=1, tenue_etoiles1=1, tenue_etoiles2=1).items()})
    lin = lambda p, a, b, lo=-1, hi=1: {'from': p, 'map': [lo, hi, a, b]}
    rect = lambda b: dict(position=[round((b[0] + b[2]) / 2, 2), round((b[1] + b[3]) / 2, 2)], size=[round(b[2] - b[0], 2), round(b[3] - b[1], 2)])
    image = lambda n, b, **k: dict(image=n.replace('-', '_'), src=f'assets/{n}.webp', **rect(b), **k)
    grp = lambda n, kids, **k: dict(group=n, children=kids, **k)

    def solo(nom, prop, *kids):
        return dict(solo=nom, bind=dict(active=prop), children=[grp(f'{nom}_c{i}', k) for i, k in enumerate(kids)])

    def eclaire(n, dx=0, dy=0, skin=None):
        """Ombre et lisere d'une image de tenue, pour la lumiere de droite et celle de gauche."""
        dep = lambda P: [[[round(x - dx, 2), round(y - dy, 2)] for x, y in p] for p in P]
        nom = n.replace('-', '_')

        def forme(pre, P, prop, blend, **b):
            P = dep(P)
            q = dict(path=f'{pre}_{nom}', d=d_of(P), fill='#FFFFFF', evenOdd=True, blend=blend, bind=dict(fill=prop, **b))
            if skin:
                q['skin'] = dict(bones=skin[0], weights=[skin[1](x, y) for p in P for x, y in p])
            return q
        cote = lambda c: [forme('ombre_' + c, T[n][c]['ombre'], 'cShade', 'multiply'), forme('lisere_' + c, T[n][c]['lisere'], 'cRim', 'screen', opacity='rimA')]
        cote_ = lambda c: [q for q in cote(c) if q['d']]
        return [forme('teinte', T[n]['sil'], 'cLit', 'multiply'),
                grp('droite_' + nom, cote_('d'), bind=dict(opacity=lin('lumiereGauche', 1, 0, 0, 1))),
                grp('gauche_' + nom, cote_('g'), opacity=0, bind=dict(opacity='lumiereGauche'))]

    # ================= corps
    torse, bras = cherche('avatar_torse_o'), cherche('avatar_bras_o')

    # ---- cape de Batman : les deux bords suivent un os chacun
    b = T['bat-corps']['box']
    larg, haut = T['bat-corps']['px']
    ux, uy = (b[2] - b[0]) / larg, (b[3] - b[1]) / haut

    def pli(x, y):
        k = ss(850, 1230, y)
        bord = 225 - 125 * ss(820, 1240, y)                       # bord exterieur de la cape, a gauche
        gche, dte = k * (1 - ss(20, 110, x - bord)), k * (1 - ss(20, 110, (842 - bord) - x))
        w = dict(cape_g=round(gche, 3), cape_d=round(dte, 3))
        w = {q: v for q, v in w.items() if v > .004}
        w['cape_fixe'] = round(1 - sum(w.values()), 3)
        return {q: v for q, v in w.items() if v > .004}
    cols = [0, .05, .1, .16, .23, .32, .5, .68, .77, .84, .9, .95, 1]
    rows = [0, .22, .36, .5, .64, .78, .9, 1]
    V = [[round(larg * (i - .5), 2), round(haut * (j - .5), 2)] for j in rows for i in cols]
    nc = len(cols)
    tri = [t for j in range(len(rows) - 1) for i in range(nc - 1) for p in [j * nc + i] for t in ([p, p + 1, p + nc], [p + 1, p + nc + 1, p + nc])]
    os_cape = ['cape_fixe', 'cape_g', 'cape_d']
    corps_bat = image('bat-corps', b, mesh=dict(vertices=V, triangles=tri),
                      skin=dict(bones=os_cape, weights=[pli(b[0] + (x + larg / 2) * ux, b[1] + (y + haut / 2) * uy) for x, y in V]))
    batman = [dict(bone='cape_fixe', position=[0, 0], length=10),
              *[grp(f'cape_{c}_o', [dict(bone=f'cape_{c}', length=10)], bind=dict(x=lin(f'tenue_cape_{c}', -24, 24), y=lin(f'tenue_cape_{c}', 5, -5))) for c in 'gd'],
              corps_bat, *eclaire('bat-corps', skin=(os_cape, pli))]

    # ---- armure de RoboCop : bras rigides derriere le buste, bande de reflet qui balaie le metal
    def bras_robo(c, x, y):
        n = f'robo-bras-{c}'
        im = image(n, T[n]['box'])
        im['position'] = [round(im['position'][0] - x, 2), round(im['position'][1] - y, 2)]
        return grp(f'robo_epaule_{c}', [im, *eclaire(n, x, y)], position=[x, y], bind=dict(rotation=lin(f'tenue_bras_{c}', -.12, .12)))
    voile = lambda a: dict(gradient=dict(type='linear', **{'from': [-60, 0], 'to': [60, 0]}, stops=[[0, '#FFFFFF00'], [.42, f'#EAF6FF{a}'], [.58, f'#EAF6FF{a}'], [1, '#FFFFFF00']]))
    reflet = grp('robo_reflets', [grp('robo_reflet', [dict(rect='robo_bande', size=[120, 900], rotation=20, fill=voile('78')),
                                                      dict(rect='robo_bande_fine', position=[92, 0], size=[26, 900], rotation=20, fill='#EAF6FF38')],
                                      position=[420, 1010], bind=dict(x=lin('tenue_reflet', -160, 1000)))], clip='teinte_robo_buste')
    robocop = [bras_robo('g', 185.4, 946), bras_robo('d', 654, 946), image('robo-buste', T['robo-buste']['box']), *eclaire('robo-buste'), reflet]

    # ================= tete
    def zcasque(x, y):                         # une coque un peu plus large et plus en avant que le visage
        r = min(1, abs(x) / 116)
        return PROF_CASQUE * math.sqrt(1 - r * r) * (1 - .3 * ss(-70, 5, y)), ss(.74, 1, r) * .85, 0
    poids = lambda x, y: weights((x, y, x + 1, y + 1), [1, 1], zcasque)[0]
    loc = lambda q: [q[0] - PX, q[1] - PY, q[2] - PX, q[3] - PY]

    def coiffe(n):
        q = loc(T[n]['box'])
        m = [12, 9]
        return [image(n, q, mesh=m, skin=dict(bones=BN, weights=weights(q, m, zcasque))), *eclaire(n, PX, PY, skin=(BN, poids))]
    fond = lambda n, w, h, y: dict(ellipse=n, position=[0, y], size=[w, h], fill='#121317')     # l'interieur de la coque, derriere le visage

    vis = [[round(x - PX, 2), round(y - PY, 2)] for x, y in T['visiere']]
    vy = sum(y for _, y in vis) / len(vis)
    halo = lambda r, c, a: dict(gradient=dict(type='radial', center=[0, 0], radius=r, stops=[[0, c + a], [.4, c + '99'], [1, c + '00']]))
    voyant = grp('robo_visiere', [
        dict(path='robo_fente', d=d_of([vis]), fill='#FF1E1E16', skin=dict(bones=BN, weights=[poids(x, y) for x, y in vis])),
        grp('robo_voyant_clip', [grp('robo_voyant_t', [grp('robo_voyant', [
            dict(ellipse='robo_lueur', size=[104, 40], blend='screen', fill=halo(52, '#FF2A1A', 'E6')),
            dict(ellipse='robo_coeur', size=[30, 7], fill='#FFD9CC')],
            position=[0, round(vy, 2)], bind=dict(x=lin('tenue_balayage', -BALAYAGE, BALAYAGE), opacity='tenue_voyant'))])], clip='robo_fente')])

    # ================= la Singularite
    ESP = 900 * .74
    compteur = [0]

    def espace(clip, x, y, k=1.0):
        compteur[0] += 1
        i = compteur[0]
        return grp(f'espace_{i}', [grp(f'espace_{i}_d', [dict(image=f'espace_im{i}', src='assets/espace.webp', position=[0, 0], size=[round(ESP * k), round(ESP * k)], blend='screen', opacity=.72)],
                                       position=[x, y], bind=dict(x=lin('tenue_derive_x', x - 40, x + 40), y=lin('tenue_derive_y', y - 40, y + 40)))], clip=clip)

    def contour(nom, P, larges=((3.2, ROSE_CLAIR, 1),), skin=None):
        d = d_of(P)
        out = []
        for i, (w, c, a) in enumerate(larges):
            q = dict(path=f'esp_{nom}_{i}', d=d, opacity=a, stroke=dict(color=c, width=w, join='round'))
            if skin:
                q['skin'] = copy.deepcopy(skin)
            out.append(q)
        return grp(f'esp_trait_{nom}', out, bind=dict(opacity='tenue_halo'))
    LARGE = ((30, ROSE, .10), (17, ROSE, .16), (8, ROSE, .4))
    peau = lambda n, fn, bones: dict(bones=bones, weights=[fn(x, y) for p in LT[n]['sil'] for x, y in p])
    sk_visage = peau('face-base', g['wface'], g['MESH']['skin']['bones'])
    sk_cheveux = copy.deepcopy(cherche('lit_face_hair')['skin'])       # meches au vent comprises (module 40)

    def etoiles(n, boite, graine):
        random.seed(graine)
        out = []
        for i in range(n):
            x, y, r = random.uniform(boite[0], boite[2]), random.uniform(boite[1], boite[3]), random.choice([5, 7, 10])
            q = .13 * r
            pts = [[round(x + (r if a % 2 == 0 else q) * math.cos(a * math.pi / 4), 1), round(y + (r if a % 2 == 0 else q) * math.sin(a * math.pi / 4), 1)] for a in range(8)]
            out.append((i % 3, pts))
        return [dict(path=f'etoiles_{graine}_{k}', d=d_of([p for j, p in out if j == k]), fill='#F3E8FF', bind=dict(opacity=f'tenue_etoiles{k}')) for k in range(3)]

    def sur(porteur, nom, kids, i=None):
        n = cherche(porteur)['children']
        n.insert(len(n) if i is None else i, solo(nom, 'tenue_espace', [], kids))
    for n, porteur in (('hoodie', 'tl_hoodie'), ('wave-body', 'tl_wave_body')):
        nom = n.replace('-', '_')
        P = LT[n]['sil']
        kids = [dict(path=f'esp_forme_{nom}', d=d_of(P), fill='#6A3CFF10'), espace(f'esp_forme_{nom}', 430, 990), contour(nom, P)]
        if n == 'hoodie':
            kids[1]['children'] += etoiles(12, (170, 850, 670, 1230), 5)
        sur(porteur, 'esp_' + nom, [grp(f'esp_{nom}_o', kids, position=[0, -1248])])
    for n, porteur in (('arm-upper', 'li_upper'), ('arm-fore', 'li_fore'), ('arm-d0', 'li_d0'), ('arm-d1', 'li_d1'), ('arm-d2', 'li_d2')):
        P = LT[n]['sil']
        forme = cherche('lit_' + n.replace('-', '_'))
        haut_de = cherche({'arm-upper': 't_arm', 'arm-fore': 'fore_g', 'arm-d0': 't_d0', 'arm-d1': 't_d1', 'arm-d2': 't_d2'}[n])
        nom = n.replace('-', '_')
        q = dict(path=f'esp_forme_{nom}', d=d_of(P), fill='#6A3CFF10')
        if 'skin' in forme:
            q['skin'] = copy.deepcopy(forme['skin'])
        pos = (0, -60) if n == 'arm-fore' else (240, 960)
        kids = [q, espace(f'esp_forme_{nom}', *pos), contour(nom, P, ((8, ROSE, .3), (3.2, ROSE_CLAIR, 1)), q.get('skin'))]
        k = next((i + 1 for i, c in enumerate(haut_de['children']) if c.get('group') == 'salon_paire_' + porteur), len(haut_de['children']))
        haut_de['children'].insert(k, solo('esp_' + nom, 'tenue_espace', [], kids))

    # visage : nebuleuse par-dessus peau, yeux et bouche assombris, puis la bouche redessinee en rose
    ecart = next(n for n in mouth_g['children'] if n['group'] == 'fs_mouth')
    morph = next(n for n in ecart['children'] if n.get('path') == 'mouth')
    bouche = dict(path='esp_bouche', d=morph['d'], morph=copy.deepcopy(morph['morph']), skin=copy.deepcopy(morph['skin']), fill='#FF5AE666', stroke=dict(color='#FFC2F8', width=9, join='round'))
    for k, a in anims.items():
        if k.startswith('v_'):
            a['tracks']['esp_bouche.morph'] = copy.deepcopy(a['tracks']['mouth.morph'])
    lueur_bouche = grp('esp_bouche_t', [grp('esp_bouche_fs', [bouche], position=ecart['position'], scale=ecart['scale'])], bind=dict(opacity=lin('tenue_voix', .5, 1, 0, 1)))
    P = LT['face-base']['sil']
    visage = [dict(path='esp_forme_visage', d=d_of(P), fill='#4A22D030', skin=sk_visage), espace('esp_forme_visage', 20, -60, .8), contour('visage', P, skin=sk_visage), lueur_bouche]
    P = LT['face-hair']['sil']
    cheveux = [dict(path='esp_forme_cheveux', d=d_of(P), fill='#6A3CFF24', skin=sk_cheveux), espace('esp_forme_cheveux', -30, -120, .8), contour('cheveux', P, skin=sk_cheveux)]
    oreilles = [contour('oreilles', LT['ear-l']['sil'] + LT['ear-r']['sil'])]

    def oeil(s, x):
        return grp(f'esp_oeil_{s}', [
            dict(ellipse=f'esp_verre_{s}', size=[45, 45], fill='#2A0610E8'),
            grp(f'esp_iris_{s}_o', [dict(ellipse=f'esp_iris_{s}', size=[46, 40], blend='screen', fill=halo(23, ROUGE, 'FF')), dict(ellipse=f'esp_coeur_{s}', size=[13, 9], fill='#FFB9A6')],
                bind=dict(x=lin('gazeX', -8.5, 8.5), y=lin('gazeY', -6.5, 6.5), scaleY=lin('blink', 1, .06), opacity=lin('tenue_voix', .82, 1, 0, 1)))], position=[round(x, 2), round(HY(1072), 2)])
    yeux = grp('esp_yeux_t', [oeil('g', HX(800)), oeil('d', HX(2 * g['CX'] - 800))])

    # ================= assemblage
    hc = head['children']
    pos = lambda key, val: next(i for i, n in enumerate(hc) if n.get(key) == val)
    pris = lambda key, val: hc.pop(pos(key, val))
    # derriere le visage : oreilles, ou l'interieur du casque / du masque ; et le halo de la Singularite
    i = pos('group', 'ears_t')
    oreilles_t = hc.pop(i)
    oreilles_t['children'].append(solo('esp_oreilles', 'tenue_espace', [], oreilles))
    hc.insert(i, solo('s_oreilles', 'tenue_corps', [oreilles_t], [grp('coque_bat_t', [fond('coque_bat', 158, 210, -95)])], [grp('coque_robo_t', [fond('coque_robo', 176, 230, -105)])]))
    hc.insert(i, solo('esp_halo_tete', 'tenue_espace', [], [contour('halo_cheveux', LT['face-hair']['sil'], LARGE, sk_cheveux), contour('halo_visage', LT['face-base']['sil'], LARGE, sk_visage)]))
    sourcils = hc[pos('group', 'brows_t')]
    sourcils['bind'] = dict(opacity='tenue_visage')

    def lisere_cache(ns):                      # sous un casque, le bord du visage ne prend plus la lumiere
        for k, n in enumerate(ns):
            if n.get('path', '').startswith('rim_') or n.get('path', '').startswith('salon_rim_'):
                ns[k] = grp('visage_' + n['path'], [n], bind=dict(opacity='tenue_visage'))
            else:
                lisere_cache(n.get('children', []))
    lisere_cache(cherche('salon_paire_li_face')['children'])
    i = pos('group', 'salon_paire_li_face')
    hc.insert(i + 1, solo('esp_visage', 'tenue_espace', [], visage))
    i = pos('image', 'face_hair')
    ch, li = hc.pop(i), pris('group', 'salon_paire_li_hair')
    hc.insert(i, solo('s_coiffe', 'tenue_corps', [ch, li, solo('esp_cheveux', 'tenue_espace', [], cheveux)], coiffe('bat-masque'), [*coiffe('robo-casque'), voyant]))
    i = pos('image', 'face_glasses')
    lun = hc.pop(i)
    hc.insert(i, solo('s_lunettes', 'tenue_robot', [solo('esp_yeux', 'tenue_espace', [], [yeux]), lun], []))
    vm['tenue_robot'] = num(0)

    corps = torse['children'][:]
    torse['children'][:] = [solo('esp_halo_corps', 'tenue_espace', [], [grp('halo_hoodie', [contour('halo_corps', LT['hoodie']['sil'], LARGE)]), grp('halo_salut', [contour('halo_corps_salut', LT['wave-body']['sil'], LARGE)], opacity=0)]), solo('s_corps', 'tenue_corps', corps, batman, robocop)]
    bras['children'][:] = [solo('s_bras', 'tenue_corps', bras['children'][:], [], [])]

    for a in anims.values():                   # le halo change de corps avec le salut
        tr = a['tracks']
        for de, vers in (('tl_hoodie', 'halo_hoodie'), ('tl_wave_body', 'halo_salut')):
            if de + '.opacity' in tr:
                tr[vers + '.opacity'] = copy.deepcopy(tr[de + '.opacity'])

    # ce qui n'a pas d'os suit la tete en se decalant selon sa profondeur
    # deja en place pour eyes_t, mouth_t...
    for n, z in (('robo_voyant_t', 78), ('esp_bouche_t', 64), ('esp_yeux_t', 74), ('coque_bat_t', -10), ('coque_robo_t', -10)):
        anims['turn']['tracks'][n + '.x'] = dict(expr=f'{z}*sin({g["a"]})')
        anims['turn']['tracks'][n + '.scaleX'] = dict(expr=f'cos({g["a"]})')
        anims['nod']['tracks'][n + '.y'] = dict(expr=f'{z}*sin({g["b"]})')
