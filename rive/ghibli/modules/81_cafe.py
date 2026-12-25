"""Cafe, un soir de pluie : la rue derriere la vitre (nuages, pluie, un passant au parapluie), la buee qu'on essuie,
le chat qui dort, la machine qui coule un cafe et sa vapeur."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from decor import Decor, defile, degrade, groupe, halo, pivot, pluie, rect, val, vapeur  # noqa: E402

FENETRE = (272, 146, 552, 750)
# La buee : une grille de morceaux qui se chevauchent, chacun a son nombre (cafeBuee<rang * COLS + colonne>).
COLS, RANGS, PAS_X, PAS_Y, BX, BY = 4, 6, 70, 68, 307, 206
TASSE = (711, 737)      # sous la machine (hors du cadre d'un telephone)
SERVIE = (640, 795)     # servie, sur le comptoir : la, un telephone la montre


def passant():
    """De profil, dans la rue : un parapluie rouge, un manteau. Sa marche est le balancement de l'ensemble."""
    noir = '#0E1722'
    corps = [
        dict(path='cafe_p_jambes', d='M-9 96 L-13 150 L-4 150 L1 104 L8 150 L17 150 L11 94 Z', fill='#111A26'),
        dict(path='cafe_p_manteau', d='M-12 18 C-20 40 -23 72 -21 104 L20 104 C22 74 18 40 10 18 C4 12 -6 12 -12 18 Z', fill='#26384C', stroke=dict(color=noir, width=1.6)),
        dict(path='cafe_p_tete', d='M-7 -4 C-8 10 -3 17 3 16 C10 15 11 8 10 1 C10 -10 -5 -12 -7 -4 Z', fill='#4C4550', stroke=dict(color=noir, width=1.4)),
        dict(path='cafe_p_manche', d='M10 -46 L12 44', stroke=dict(color=noir, width=2)),
        dict(path='cafe_p_bras', d='M-3 28 C2 44 8 48 13 44 L12 36 C8 36 5 30 3 24 Z', fill='#2F4459', stroke=dict(color=noir, width=1.3)),
        dict(path='cafe_p_parapluie', d='M-52 -12 C-46 -44 -18 -60 10 -60 C38 -60 64 -44 70 -12 C62 -18 52 -18 46 -11 C38 -18 26 -18 19 -11 C12 -18 0 -18 -6 -11 C-14 -18 -26 -18 -32 -11 C-38 -18 -46 -18 -52 -12 Z',
             fill=degrade(-60, -10, [0, '#C25548'], [1, '#7E2F32']), stroke=dict(color=noir, width=2)),
        dict(path='cafe_p_baleines', d='M10 -60 C0 -48 -5 -30 -6 -11 M10 -60 C18 -48 19 -30 19 -11 M10 -60 C-16 -52 -28 -32 -32 -11 M10 -60 C34 -52 44 -32 46 -11', stroke=dict(color='#5A2026', width=1.2)),
    ]
    return groupe('cafe_passant', [groupe('cafe_passant_pas', corps, bind=dict(y='cafePassantPas'))], position=[0, 500], scale=.95,
                  bind=dict(x=val('cafePassant', 205, 620)))


def applique(g):
    D = Decor('cafe', 'bgCafe')
    b = D.B
    k, ox, oy = .62, 143, 146
    q = b['rue']
    nw, nh = b['nuages'][2], b['nuages'][3]
    nuages = lambda dy, e: lambda i: [D.image('nuages', (268, 130 + dy, 268 + nw * e + 1, 130 + dy + nh * e))]
    dehors = [
        rect('cafe_ciel', *FENETRE, '#1E3444'),
        defile('cafe_nuages_a', 'cafeNuagesA', nw * 1.05, nuages(-20, 1.05)),
        groupe('cafe_nuages_bg', [defile('cafe_nuages_b', 'cafeNuagesB', nw * .9, nuages(96, .9))], opacity=.7),
        D.image('rue', (ox + q[0] * k, oy + q[1] * k, ox + q[2] * k, oy + q[3] * k)),
        halo('cafe_reverbere', 284, 352, 74, [0, '#FFD88C80'], [.4, '#FFB85A30'], [1, '#FF9A3A00'], opacity=.6, bind=dict(opacity='cafeReverbere')),
        halo('cafe_reverbere2', 522, 394, 74, [0, '#FFD88C80'], [.4, '#FFB85A30'], [1, '#FF9A3A00'], opacity=.6),
        pluie('cafe_pluie_a', 'pluieA', FENETRE, 24, 40, .12, 1.0, '#B4CEDD5C', 13),
        passant(),
        pluie('cafe_pluie_b', 'pluieB', FENETRE, 13, 66, .12, 1.6, '#CFE2EE80', 18),
        D.image('gouttes', (270, 142, 555, 541)), D.image('gouttes', (270, 460, 555, 859)),
    ]
    rd = random.Random(2)
    buee = groupe('cafe_buee', [
        D.image('buee', (BX + c * PAS_X - 78 + rd.uniform(-5, 5), BY + r * PAS_Y - 86, BX + c * PAS_X + 78, BY + r * PAS_Y + 86),
                opacity=1, bind=dict(opacity=f'cafeBuee{r * COLS + c}')) for r in range(RANGS) for c in range(COLS)], opacity=.62)

    def tasse(nom, x, y, e, vue, plein):
        """La tasse, posee en (x, y). `vue` et `plein` : ses deux nombres (la voir, et le cafe dedans)."""
        trait = dict(color='#2A1A14', width=2, join='round', cap='round')
        cafe = dict(opacity=0, bind=dict(opacity=plein)) if plein else {}
        return groupe(nom, [
            dict(ellipse=nom + '_o', position=[1, 13], size=[46, 8], fill='#00000055'),
            dict(path=nom + '_anse', d='M15 -6 C30 -9 28 8 12 6', stroke=dict(color='#2A1A14', width=6, cap='round')),
            dict(path=nom + '_anse2', d='M15 -6 C28 -8 26 7 12 6', stroke=dict(color='#E9DCC4', width=2.6, cap='round')),
            dict(path=nom + '_c', d='M-19 -12 C-19 6 -12 14 0 14 C12 14 19 6 19 -12 Z',
                 fill=dict(gradient=dict(type='linear', **{'from': [-19, 0], 'to': [19, 0]}, stops=[[0, '#F6EBD6'], [.55, '#E4D4B8'], [1, '#B49A80']])), stroke=trait),
            dict(ellipse=nom + '_h', position=[0, -12], size=[38, 9], fill='#D9C7A8', stroke=trait),
            dict(ellipse=nom + '_k', position=[0, -11.4], size=[31, 6], fill='#4A2A1A', **cafe),
        ], position=[x, y], scale=e, opacity=0, bind=dict(opacity=vue))
    x, y = TASSE
    sx, sy = SERVIE
    dessous = tasse('cafe_tasse', x, y, 1, 'cafeTasse', 'cafePlein')
    servie = tasse('cafe_servie', sx, sy, 1.3, 'cafeServie', None)
    filets = groupe('cafe_filets', [
        dict(path='cafe_filet_a', d='M707 677 L706 724', stroke=dict(color='#4B2817', width=2.4, cap='round')),
        dict(path='cafe_filet_b', d='M721 682 L716 724', stroke=dict(color='#4B2817', width=2.4, cap='round')),
        dict(path='cafe_filet_c', d='M707 677 L706 724 M721 682 L716 724', stroke=dict(color='#A8683A', width=.8, cap='round'))],
        opacity=0, bind=dict(opacity='cafeCoule'))
    fine, t1 = vapeur('cafe_vap_t', sx, sy - 18, 5, 104, 17, 3.6, 3)
    jet, t2 = vapeur('cafe_vap_m', 690, 700, 7, 210, 46, 2.7, 9)
    chat = pivot('cafe_chat', 92, 512, [D.image('chat')], bind=dict(scaleY=val('cafeChatSouffle', 1, 1.05), scaleX=val('cafeChatSouffle', 1, .992)))
    lampes = groupe('cafe_lampes', [halo(f'cafe_lampe{i}', X, Y, 175, [0, '#FFE0A070'], [.2, '#FFC87638'], [.6, '#FF9A3A10'], [1, '#FF8A2000'])
                                    for i, (X, Y) in enumerate(((45, 278), (683, 350), (800, 278)))], opacity=.6, bind=dict(opacity='cafeLampes'))
    piece = [D.image('salle'), chat, dessous, filets, servie, groupe('cafe_vapeur_t', [fine], opacity=0, bind=dict(opacity='cafeFumet')),
             groupe('cafe_vapeur_m', [jet], opacity=0, bind=dict(opacity='cafeVapeur')), lampes]
    D.scene(g, [*dehors, buee, *piece], 'cafeNuagesA', 'cafeNuagesB', 'cafePassant', 'cafePassantPas', 'cafePlein', 'cafeTasse', 'cafeServie', 'cafeCoule', 'cafeFumet',
            'cafeVapeur', 'cafeChatSouffle', cafeReverbere=.6, cafeLampes=.6, **{f'cafeBuee{i}': .8 for i in range(COLS * RANGS)})
    D.boucle(g, 'cafe_fumet', '3.6s', t1)
    D.boucle(g, 'cafe_jet', '2.7s', t2)
