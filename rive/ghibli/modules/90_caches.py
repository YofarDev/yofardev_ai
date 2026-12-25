"""Ce qui ne se voit pas ne se calcule pas. A opacite 0, Rive ne dessine pas un calque mais continue de deformer ses
traces et ses maillages a chaque respiration ; un `solo` arrete tout ce qui n'est pas son enfant montre.
Deux cas dans l'avatar : le bras et le corps du salut, et son eclairage de l'autre cote (lumiereGauche)."""
import re

SEUIL = .0005      # en dessous, l'eclairage de ce cote est invisible (1/255 = .004)


def images(t):
    """Un temps de cle en images (60 par seconde)."""
    if isinstance(t, str):
        v = float(re.match(r'[\d.]+', t)[0])
        return round(v if t.endswith('f') else v * 60)
    return round(t * 60)


def un_seul(g, parent, nom, noms, vide=None):
    """Les groupes `noms` de `parent`, montres un a la fois par leur opacite, deviennent les enfants d'un solo."""
    kids = parent['children']
    i = kids.index(next(n for n in kids if n.get('group') in noms))
    pris = kids[i:i + len(noms)]
    assert [n['group'] for n in pris] == list(noms), nom
    for n in pris:
        n.pop('opacity', None)
    solo = dict(solo=nom, active=vide or noms[0], children=([dict(group=vide, children=[])] if vide else []) + pris)
    kids[i:i + len(noms)] = [solo]
    for a, anim in g['anims'].items():
        t = anim['tracks']
        cles = {n: [(images(k[0]), k[1]) for k in t.pop(n + '.opacity')] for n in noms if n + '.opacity' in t}
        if not cles:
            continue
        piste = []
        for f in sorted({f for c in cles.values() for f, _ in c}):
            vus = [n for n, c in cles.items() if [v for q, v in c if q <= f][-1]]
            assert len(vus) == 1 or (vide and not vus), (a, nom, f, vus)
            montre = vus[0] if vus else vide
            if not piste or piste[-1][1] != montre:
                piste.append([f'{f}f' if f else 0, montre])
        t[nom + '.active'] = piste


def applique(g):
    cherche = g['cherche']

    def parent(nom, ns=None):
        for n in g['nodes'] if ns is None else ns:
            kids = n.get('children', [])
            if any(c.get('group') == nom for c in kids):
                return n
            p = parent(nom, kids)
            if p:
                return p
    un_seul(g, parent('t_arm'), 'bras_montre', ('t_arm', 't_d0', 't_d1', 't_d2'), 'bras_aucun')
    un_seul(g, parent('t_hoodie'), 'corps_montre', ('t_hoodie', 't_wave'))
    un_seul(g, parent('tl_hoodie'), 'corps_lumiere', ('tl_hoodie', 'tl_wave_body'))
    un_seul(g, parent('halo_hoodie'), 'corps_halo', ('halo_hoodie', 'halo_salut'))

    # l'eclairage de gauche et celui de droite : chacun s'arrete quand l'autre est seul
    cotes = dict(salon_ga_=('EclaireGauche', '>', SEUIL, 'non'), salon_dr_=('EclaireDroite', '<', 1 - SEUIL, 'oui'))
    solos = {c: [] for c in cotes}

    def paires(ns):
        for n in ns:
            nom = n.get('group', '')
            debut = next((c for c in cotes if nom.startswith(c)), None)
            if debut:
                solos[debut].append(nom)
                n['children'] = [dict(solo=nom + '_vu', active=f'{nom}_{cotes[debut][3]}', children=[
                    dict(group=nom + '_non', children=[]), dict(group=nom + '_oui', children=n['children'])])]
            else:
                paires(n.get('children', []))
    paires(g['nodes'])
    contraire = {'>': '<=', '<': '>='}
    for debut, (couche, signe, seuil, depart) in cotes.items():
        for etat in ('oui', 'non'):
            g['anims'][f'{couche}_{etat}'] = dict(duration='1f', tracks={f'{nom}_vu.active': [[0, f'{nom}_{etat}']] for nom in solos[debut]})
        g['couches'].append(dict(name=couche, entry=depart, states={e: f'{couche}_{e}' for e in ('oui', 'non')}, transitions=[
            {'from': 'non', 'to': 'oui', 'when': f'lumiereGauche {signe} {seuil}'},
            {'from': 'oui', 'to': 'non', 'when': f'lumiereGauche {contraire[signe]} {seuil}'}]))
