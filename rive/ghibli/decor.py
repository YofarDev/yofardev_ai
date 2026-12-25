"""Outils communs aux modules des decors charges a la demande (modules/8x_<decor>.py).

Leurs images ne sont pas dans stage.riv : le fichier les nomme `<StagePlace>-<nom>` et l'app les charge quand le decor
est demande (assets/rive/stage/). Rien n'y boucle tout seul : chaque mouvement est un nombre ecrit par l'app, sauf les
couches de `boucle` (et de `quand_visible`), qui ne tournent que quand le decor se voit."""
import json
import os
import random

ICI = os.path.dirname(os.path.abspath(__file__))


class Decor:
    def __init__(self, lieu, fond):
        self.lieu, self.fond = lieu, fond            # nom du StagePlace, nombre de son fondu
        self.B = json.load(open(f'{ICI}/{lieu}_boites.json'))
        self.n = 0

    def image(self, nom, box=None, **k):
        x0, y0, x1, y1 = box or self.B[nom]
        self.n += 1
        return dict(image=f'{self.lieu}_{nom}_{self.n}'.replace('-', '_'), src=f'assets/{self.lieu}-{nom}.webp', asset=dict(mode='reference'),
                    position=[round((x0 + x1) / 2, 2), round((y0 + y1) / 2, 2)], size=[round(x1 - x0, 2), round(y1 - y0, 2)], **k)

    def scene(self, g, kids, *nombres, **defauts):
        """Pose le decor par-dessus les autres et declare ses nombres."""
        g['cherche']('back')['children'].append(groupe(f'sc_{self.lieu}', kids, opacity=0, bind=dict(opacity=self.fond)))
        g['vm'][self.fond] = g['num'](0)
        g['vm'].update({n: g['num'](0) for n in nombres}, **{n: g['num'](v) for n, v in defauts.items()})

    def boucle(self, g, nom, duree, pistes):
        """Une boucle qui ne tourne que quand le decor se voit."""
        g['anims'][nom] = dict(duration=duree, loop=True, tracks=pistes)
        quand_visible(g, nom, self.fond, nom, pistes)


def quand_visible(g, couche, fond, etat, pistes):
    """Une couche qui ne tourne que quand le decor se voit (`fond` > 0) : cache, il coutait autant que visible.
    `etat` : une animation ou un melange (blend) ; `pistes` : les siennes, dont la premiere sert a l'arret."""
    premiere, piste = next(iter(pistes.items()))
    g['anims'][couche + '_off'] = dict(duration='1f', tracks={premiere: piste[:1] if isinstance(piste, list) else piste})
    g['couches'].append(dict(name=couche, entry='off', states=dict(off=couche + '_off', on=etat), transitions=[
        {'from': 'off', 'to': 'on', 'when': f'{fond} > 0'}, {'from': 'on', 'to': 'off', 'when': f'{fond} == 0'}]))


def groupe(nom, kids, **k):
    return dict(group=nom, children=kids, **k)


def pivot(nom, x, y, kids, **k):
    """Groupe qui tourne ou s'etire autour de (x, y) ; ses enfants sont donnes en coordonnees du plan."""
    return dict(group=nom, position=[x, y], children=[dict(group=nom + '_o', position=[-x, -y], children=kids)], **k)


def val(prop, a, b, lo=0, hi=1):
    """Attention : myotion ne borne pas, prop doit rester entre lo et hi."""
    return {'from': prop, 'map': [lo, hi, round(a, 4), round(b, 4)]}


def rect(nom, x0, y0, x1, y1, fill, **k):
    return dict(rect=nom, position=[(x0 + x1) / 2, (y0 + y1) / 2], size=[x1 - x0, y1 - y0], fill=fill, **k)


def halo(nom, x, y, r, *stops, **k):
    k.setdefault('blend', 'screen')
    return dict(ellipse=nom, position=[x, y], size=[2 * r, 2 * r], fill=dict(gradient=dict(type='radial', center=[0, 0], radius=r, stops=[list(s) for s in stops])), **k)


def degrade(y0, y1, *stops):
    return dict(gradient=dict(type='linear', **{'from': [0, y0], 'to': [0, y1]}, stops=[list(s) for s in stops]))


def defile(nom, prop, tour, copie, sens=-1, axe='x'):
    """Une bande de periode `tour` qui glisse sans fin quand prop va de 0 a 1 ; copie(i) dessine l'exemplaire i."""
    kids = [groupe(f'{nom}_{i}', copie(i), position=[i * tour, 0] if axe == 'x' else [0, i * tour]) for i in (0, 1)]
    a, b = (0, -tour) if sens < 0 else (-tour, 0)
    return groupe(nom, kids, bind={axe: val(prop, a, b)})


def pluie(nom, prop, box, n, long_, pente, largeur, couleur, seed):
    """Un rideau de traits de pluie qui tombe quand prop va de 0 a 1 (un seul trace, dessine deux fois)."""
    x0, y0, x1, y1 = box
    rd = random.Random(seed)
    h = y1 - y0
    d = []
    for i in range(n):
        x = x0 + (i + rd.random()) * (x1 - x0) / n
        y = y0 + rd.random() * h
        k = long_ * rd.uniform(.55, 1.25)
        d.append(f'M{x + pente * k:.1f} {y:.1f} L{x:.1f} {y + k:.1f}')
    tr = ' '.join(d)
    # en tombant d'un tour, la pluie glisse aussi sur le cote : la pente du trait
    return groupe(nom, [dict(path=f'{nom}_{i}', d=tr, position=[0 - i * 0 + (1 - i) * pente * h, (i - 1) * h],
                             stroke=dict(color=couleur, width=largeur, cap='round')) for i in (0, 1)],
                  bind=dict(y=val(prop, 0, h), x=val(prop, 0, -pente * h)))


def eclair(nom, x, y0, y1, seed, ecart=26, branches=3):
    """Un eclair dessine : trait principal en zigzag et branches, avec sa lueur."""
    rd = random.Random(seed)

    def brise(x, y, x2, y2, n, e):
        pts = [(x, y)]
        for i in range(1, n + 1):
            t = i / n
            pts.append((x + (x2 - x) * t + (rd.uniform(-e, e) if i < n else 0), y + (y2 - y) * t + rd.uniform(-4, 4)))
        return pts
    tronc = brise(x, y0, x + rd.uniform(-ecart * 1.5, ecart * 1.5), y1, 11, ecart * .55)
    traces = [tronc]
    for _ in range(branches):
        a = tronc[rd.randint(2, 7)]
        s = rd.choice((-1, 1))
        traces.append(brise(*a, a[0] + s * rd.uniform(30, 70), a[1] + rd.uniform(50, 120), 5, 8))
    d = lambda q: 'M' + ' L'.join(f'{a:.1f} {b:.1f}' for a, b in q)
    tout, gros = ' '.join(d(q) for q in traces), d(tronc)
    return groupe(nom, [dict(path=f'{nom}_l', d=gros, stroke=dict(color='#9CC8FF55', width=15, cap='round', join='round')),
                        dict(path=f'{nom}_h', d=tout, stroke=dict(color='#CFE6FF88', width=5.5, cap='round', join='round')),
                        dict(path=f'{nom}_t', d=tout, stroke=dict(color='#FFFFFF', width=1.8, cap='round', join='round'))])


def vapeur(nom, x, y, n, haut, rayon, duree, seed, couleur='#FFFFFF'):
    """Des bouffees de vapeur qui montent en s'elargissant et se tordent. Rend (noeud, pistes pour `boucle`)."""
    rd = random.Random(seed)
    kids, tr = [], {}
    for i in range(n):
        ph, w, s = i / n, rd.uniform(.25, .5) * rayon, rd.choice((-1, 1))
        q = f'mod(p+{ph:.3f},1)'
        kids.append(dict(ellipse=f'{nom}_{i}', position=[x, y], size=[2 * rayon, 2.5 * rayon], opacity=0,
                         fill=dict(gradient=dict(type='radial', center=[0, 0], radius=rayon * 1.12,
                                                 stops=[[0, couleur + '8C'], [.45, couleur + '55'], [1, couleur + '00']]))))
        tr[f'{nom}_{i}.y'] = dict(expr=f'{y}-{haut}*{q}', step='4f')
        tr[f'{nom}_{i}.x'] = dict(expr=f'{x}+{s * w:.2f}*sin({q}*5.5+{ph * 3:.2f})*{q}', step='4f')
        tr[f'{nom}_{i}.scale'] = dict(expr=f'.35+.95*{q}', step='4f')
        tr[f'{nom}_{i}.opacity'] = dict(expr=f'sin(pi*{q}^.7)^2', step='4f')
    return groupe(nom, kids), tr
