"""Le hibou sur sa branche : un seul squelette pour le corps et les cinq tetes, tout est pilote par des nombres du Dart.

Os (chacun dans un groupe lie au view model, empiles pour que chaque mouvement herite du precedent) :
  pied (immobile) ; corps (pivot aux pattes : transfert de poids, tassement, gonflement) > ventre (respiration)
  et tete (pivot au cou) > cache (corps seul : rentre la tete peinte du corps sous la tete decoupee affichee).
Le poids de tout ce qui bouge est nul sous y = BAS : pattes et bout d'aile ne bougent pas."""

BAS, PLEIN = 386, 332          # poids nul sous BAS, entier au-dessus de PLEIN
PIVOT = (690, 392)
VENTRE = (688, 352)
COU = (686, 316)


def ss(a, b, x):
    t = min(1, max(0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def poids(x, y, corps):
    w = ss(BAS, PLEIN, y)                                  # part qui bouge
    t = w * ss(334, 298, y)                                # dont la tete
    v = (w - t) * ss(304, 344, y) * ss(BAS, 356, y)        # dont le ventre
    c = t * ss(317, 302, y) if corps else 0                # dont la tete peinte du corps, a cacher
    d = dict(hibou_os_pied=1 - w, hibou_os_corps=w - t - v, hibou_os_ventre=v, hibou_os_tete=t - c, hibou_os_cache=c)
    d = dict(sorted(((k, q) for k, q in d.items() if q > .004), key=lambda kv: -kv[1])[:4])
    s = sum(d.values())
    return {k: round(q / s, 3) for k, q in d.items()}


def applique(g):
    num = g['num']

    def os_(nom, pos, rel, bind, enfants=()):
        """Groupe fixe au pivot (en coordonnees du parent), puis groupe lie qui porte l'os."""
        lie = dict(group=nom + '_b', bind=bind, children=[dict(bone=nom, position=[0, 0], rotation=0, length=20), *enfants])
        return dict(group=nom + '_p', position=[pos[0] - rel[0], pos[1] - rel[1]], children=[lie])

    cache = os_('hibou_os_cache', COU, COU, dict(scaleX='hibou_cache', scaleY='hibou_cache'))
    tete = os_('hibou_os_tete', COU, PIVOT, dict(x='hibou_tx', y='hibou_ty', rotation='hibou_trot', scaleX='hibou_tsx', scaleY='hibou_tsy'), [cache])
    ventre = os_('hibou_os_ventre', VENTRE, PIVOT, dict(scaleX='hibou_vx', scaleY='hibou_vy'))
    corps = os_('hibou_os_corps', PIVOT, (0, 0), dict(x='hibou_x', y='hibou_y', rotation='hibou_rot', scaleX='hibou_sx', scaleY='hibou_sy'), [ventre, tete])
    pied = dict(bone='hibou_os_pied', position=list(PIVOT), rotation=0, length=20)

    images = []
    for i in range(6):
        im = g['hib'](i)
        (cx, cy), (w, h) = im['position'], im['size']
        nx, ny = (7, 16) if i == 0 else (6, 8)
        os_utiles = ['hibou_os_pied', 'hibou_os_corps', 'hibou_os_ventre', 'hibou_os_tete'] + (['hibou_os_cache'] if i == 0 else [])
        im['mesh'] = [nx, ny]
        im['skin'] = dict(bones=os_utiles, weights=[poids(cx - w / 2 + w * a / nx, cy - h / 2 + h * b / ny, i == 0)
                                                     for b in range(ny + 1) for a in range(nx + 1)])
        if i:
            im['bind'] = dict(opacity=f'hibou_t{i}')
        images.append(im)

    g['cherche']('a_hibou')['children'] = [pied, corps, dict(group='hibou', children=images)]

    for k in ('h_repos', 'h_clin', 'h_tourne', 'h_penche', 'h_hulule'):
        g['anims'].pop(k)
    g['couches'].remove(g['couche']('Hibou'))
    vm = g['vm']
    for k in ('clin', 'tourne', 'penche', 'hulule'):
        vm.pop('hibou_' + k)
    for k in ('x', 'y', 'rot', 'tx', 'ty', 'trot', 't1', 't2', 't3', 't4', 't5'):
        vm['hibou_' + k] = num(0)
    for k in ('sx', 'sy', 'vx', 'vy', 'tsx', 'tsy', 'cache'):
        vm['hibou_' + k] = num(1)
