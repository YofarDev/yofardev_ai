"""Les petits dessins peints (details_prep.py), poses dans la scene : une image par son nom, et des suites d'images ou un
`solo` n'en montre qu'une a la fois. `(0, 0)` est le point d'attache du dessin."""
import json
import os

ICI = os.path.dirname(os.path.abspath(__file__))
BOITES = json.load(open(f'{ICI}/details.json'))
EMBARQUES = {'feu', 'refuge', 'salon', 'train'}      # leurs images sont dans stage.riv ; les autres se chargent avec leur lieu
f = lambda t: f'{round(t * 60)}f' if t else 0


def dessin(nom, lieu, quoi, **k):
    x0, y0, x1, y1 = BOITES[f'{lieu}-det-{quoi}']
    ou = {} if lieu in EMBARQUES else dict(asset=dict(mode='reference'))      # juste apres src : build.sh les cherche ensemble
    return dict(image=nom, src=f'assets/{lieu}-det-{quoi}.webp', **ou, position=[round((x0 + x1) / 2, 2), round((y0 + y1) / 2, 2)],
                size=[round(x1 - x0, 2), round(y1 - y0, 2)], **k)


def suite(nom, lieu, quoi, n, vide=False):
    """Les dessins `<quoi>-0` a `<quoi>-<n-1>`, un seul a la fois ; avec `vide`, il peut n'y en avoir aucun (`<nom>_rien`)."""
    kids = [dessin(f'{nom}_{i}', lieu, f'{quoi}-{i}') for i in range(n)]
    if vide:
        kids.insert(0, dict(group=f'{nom}_rien', children=[]))
    return dict(solo=f'{nom}_dessins', active=kids[0].get('group') or kids[0]['image'], children=kids)


def joue(tr, nom, cles):
    """`cles` = (secondes, numero du dessin ou None) ; le dessin tient jusqu'a la cle suivante."""
    piste = []
    for t, i in cles:
        qui = f'{nom}_{"rien" if i is None else i}'
        if not piste or piste[-1][1] != qui:
            piste.append([f(t) if piste else 0, qui])
    tr[f'{nom}_dessins.active'] = piste


def battements(tr, nom, tour, ordre, pas, plane, phase=0.):
    """Des coups d'ailes par series : `ordre` = les dessins d'un coup, `pas` = secondes par dessin, `plane` = (dessin tenu,
    [(nombre de coups, secondes de vol plane)...]). Etire pour tenir juste dans la boucle de `tour` secondes."""
    tenu, series = plane
    cles, t = [], 0.
    for coups, repos in series:
        for _ in range(coups):
            for i in ordre:
                cles.append((t, i))
                t += pas
        cles.append((t, tenu))
        t += repos
    k = tour / t
    cles = sorted(((q * k + phase * tour) % tour, i) for q, i in cles)
    # le dessin de l'instant 0 est celui qui finissait la boucle
    joue(tr, nom, ([(0, cles[-1][1])] if cles[0][0] > 0 else []) + cles)
