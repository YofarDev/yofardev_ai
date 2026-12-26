# /// script
# dependencies=["pillow","numpy","opencv-python-headless"]
# ///
"""L'atre du refuge en calques : le fond de pierre avec ses braises (repeint sans flammes), la bouilloire entiere, et
devant les flammes les buches, la grille et les braises. Sources : ref/bg-refuge-orig.webp, ref/refuge-braises.webp et
ref/refuge-bouilloire.webp (deux retouches Klein de la meme image, recalees ici).
Sortie : rig/assets/bg-refuge.webp, rig/assets/refuge-*.webp, refuge.json (boites). uv run refuge_prep.py [planche.png]"""
import sys

from prep_outils import *

R = O + '/ref/'
lire = lambda n: np.asarray(Image.open(R + n).convert('RGB')).astype(np.float32)
orig = lire('bg-refuge-orig.webp')
braises, cuivre = cale(lire('refuge-braises.webp'), orig), cale(lire('refuge-bouilloire.webp'), orig)
F = orig.shape
Z = lambda pts: [(680 + x / 4, 580 + y / 4) for x, y in pts]      # releve sur un agrandissement 4x de (680, 580)

# ---- le fond : l'ouverture du foyer vient de l'image aux braises, le reste ne bouge pas
trou = poly(F, *Z([(150, 134), (110, 200), (76, 268), (66, 380), (52, 500), (30, 620), (30, 760), (44, 900), (36, 1010), (20, 1090), (110, 1150), (180, 1230), (420, 1250), (440, 1120), (608, 1100), (640, 1100), (640, 134)]))
trou = flou(ero(trou, 3), 2.2)
fond = orig * (1 - trou[..., None]) + braises * trou[..., None]
# les flammeches peintes au-dessus des buches : la vraie flamme prend leur place
meches = poly(F, *Z([(330, 560), (380, 500), (520, 640), (530, 480), (640, 470), (640, 740), (560, 732), (420, 860), (345, 800)]))
fond = fond * (1 - flou(meches, 2)[..., None]) + flou(efface(fond, meches, 9), 5) * flou(meches, 2)[..., None]
Image.fromarray(np.clip(fond, 0, 255).astype(np.uint8)).save(A + 'bg-refuge.webp', quality=88, method=6)

c = Calques('refuge', 'refuge.json')
# ---- la bouilloire, un peu plus chaude que dans l'image au feu eteint
corps = Z([(424, 312), (446, 300), (452, 240), (490, 180), (520, 160), (545, 150), (575, 158), (640, 180), (640, 756), (520, 748), (380, 722), (358, 700), (344, 620), (352, 540), (366, 506),
           (340, 470), (262, 345), (228, 336), (250, 318), (262, 290), (240, 250), (210, 240), (235, 230), (262, 250), (276, 322), (330, 390), (372, 404), (414, 402), (428, 340)])
# releve a la couleur : le cuivre est bien plus rouge que la pierre ; on ajoute le trait noir qui l'entoure
rouge = ((flou(cuivre[..., 0] - cuivre[..., 2], .7) > 34) & (dil(poly(F, *corps), 5) > .5)).astype(np.uint8)
rouge = cv2.morphologyEx(cv2.morphologyEx(rouge, cv2.MORPH_OPEN, ell(1)), cv2.MORPH_CLOSE, ell(2)).astype(np.float32)
ab = lisse(flou(dil(rouge, 2), .9), .25, .8)
c.sauve('bouilloire', cuivre * np.array([1.16, 1.04, .92], np.float32), ab)
# ---- devant les flammes : buches, grille, et le lit de braises qui fond vers le haut
buches = [Z([(158, 832), (172, 790), (228, 736), (300, 778), (425, 872), (520, 950), (640, 1050), (640, 1150), (560, 1130), (470, 1042), (330, 938), (180, 852)]),
          Z([(425, 872), (560, 742), (640, 738), (640, 850), (600, 868), (545, 910), (515, 950)]),
          Z([(236, 1046), (300, 990), (378, 950), (415, 1008), (330, 1110), (310, 1126), (262, 1106)])]
grille = [Z([(166, 906), (182, 900), (460, 960), (640, 962), (640, 984), (474, 986), (192, 930), (194, 1076), (168, 1080)]),
          Z([(262, 930), (288, 936), (286, 1010), (262, 1016)]), Z([(448, 962), (476, 962), (476, 1150), (452, 1150)])]
av = np.maximum.reduce([coupe(braises, p, 3) for p in buches] + [lisse(flou(poly(F, *p), .8), .2, .8) for p in grille])
yy = np.mgrid[:F[0], :F[1]][0].astype(np.float32)
lit = poly(F, *Z([(70, 1000), (640, 1000), (640, 1250), (420, 1250), (180, 1230), (70, 1130)])) * lisse(yy, 838, 856)
c.sauve('buches', fond, np.maximum(av, flou(lit, 2) * trou))
c.fini()

if len(sys.argv) > 1:
    d = fond * .35 + np.array([40, 160, 90], np.float32) * .65
    for n in ('bouilloire', 'buches'):
        im = np.asarray(Image.open(A + f'refuge-{n}.webp')).astype(np.float32)
        x0, y0, x1, y1 = c.boites[n]
        a = im[..., 3:] / 255
        d[y0:y1, x0:x1] = d[y0:y1, x0:x1] * (1 - a) + im[..., :3] * a
    v = np.hstack([w[590:900, 660:832] for w in (orig, fond, d)])
    Image.fromarray(np.clip(v, 0, 255).astype(np.uint8)).resize((172 * 3 * 3, 310 * 3), 1).save(sys.argv[1])
