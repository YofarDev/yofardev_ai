# /// script
# dependencies=["numpy","scipy","soundfile"]
# ///
"""Sons des sept decors charges a la demande : rendus earshot (libres, faits sur ce Mac) assembles pour l'app, mouette calculee.

uv run decors.py <dossier des rendus bruts> <assets/foley>
Bruts : `earshot make --sound a/b -o a_b.wav` pour chaque nom lu par lis() ci-dessous.
"""
import sys
from math import gcd

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

SR = 32000
B, O = (p.rstrip('/') + '/' for p in sys.argv[1:3])
H = np.random.default_rng(7)


def lis(n):
    x, r = sf.read(B + n + '.wav')
    x = x.mean(1) if x.ndim > 1 else x
    g = gcd(SR, r)
    return resample_poly(x, SR // g, r // g)


def filt(x, k, f, n=2):
    return sosfiltfilt(butter(n, f, k, fs=SR, output='sos'), x)


def boucle(x, k, f):                       # filtre sans casser la boucle : trois tours, on garde celui du milieu
    n = len(x)
    return filt(np.tile(x, 3), k, f)[n:2 * n]


def norme(x):
    return x / np.sqrt((x ** 2).mean())


def bords(x, a, b):
    x = x.copy()
    k, m = int(a * SR), int(b * SR)
    x[:k] *= np.linspace(0, 1, k)
    x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    return x


def ton(x, k):                             # plus aigu et plus court (k > 1)
    return np.interp(np.arange(0, len(x) - 1, k), np.arange(len(x)), x)


def debut(x, avant=.012, seuil=.12):       # le geste repond tout de suite
    i = int(np.argmax(abs(x) > seuil * abs(x).max()))
    return x[max(0, i - int(avant * SR)):]


def pose(z, x, t, v=1.0):
    i = int(t * SR)
    m = min(len(z) - i, len(x))
    z[i:i + m] += v * x[:m]


def ecris(n, x, pic, sr=SR, rond=True):
    x = x * 10 ** (pic / 20) / abs(x).max()
    g = gcd(SR, sr)
    if sr != SR and not rond:
        x = resample_poly(x, sr // g, SR // g)
    elif sr != SR:                         # une boucle se rechantillonne en rond
        m = len(x)
        x = resample_poly(np.tile(x, 3), sr // g, SR // g)
        x = x[len(x) // 3:len(x) // 3 + m * sr // SR]
    sf.write(O + n + '.wav', x, sr, subtype='PCM_16')
    print(f'{n:16} {len(x) / sr:5.2f} s  crete {pic}  rms {20 * np.log10(np.sqrt((x ** 2).mean())):.1f} dB', end='')
    if n.startswith('bed_'):
        print('  saut a la boucle', round(abs(x[0] - x[-1]), 4), '/ courant', round(np.abs(np.diff(x)).max(), 4), end='')
    print()


def lit(n, *voix, pic=-9, sr=SR):          # une ambiance : (son, niveau, passe-bas, passe-haut)
    longueur = max(len(lis(v[0])) for v in voix)
    x = np.zeros(longueur)
    for son, niveau, bas, haut in voix:
        x += niveau * norme(boucle(boucle(np.resize(lis(son), longueur), 'low', bas), 'high', haut))
    ecris(n, np.tanh(norme(x) / 5), pic, sr)


# ---- les ambiances
lit('bed_library', ('rain_window', 1, 4200, 120), ('clock_ticktock', .16, 3000, 200), sr=16000)
lit('bed_cafe', ('rain_window', 1, 3600, 120), ('cafe_busy', .42, 1500, 120), sr=16000)
lit('bed_waves', ('waves_sand', 1, 5200, 70), sr=16000)
lit('bed_forest', ('forest_morning', .8, 9000, 300), ('wind_trees', .55, 3500, 90), sr=24000)
lit('bed_ship', ('space_hum_ship', 1, 1600, 60), sr=16000)
lit('bed_greenhouse', ('rain_tin_roof', .7, 3800, 150), ('rain_window', .7, 6500, 200), sr=16000)

# ---- l'orage : un roulement lointain, puis un coup plus proche, tous deux etouffes par les murs
r, c = lis('thunder_roll'), lis('thunder_crack')
ecris('thunder_0', bords(filt(filt(debut(r, .1, .06), 'low', 900), 'high', 45)[:int(5.2 * SR)], .15, 2.2), -4, 16000, rond=False)
z = filt(debut(c, .02), 'low', 1300)
pose(z, filt(r, 'low', 500), .5, .8)
ecris('thunder_1', bords(filt(z, 'high', 45)[:int(5.4 * SR)], .01, 2.4), -4, 16000, rond=False)

# ---- l'horloge comtoise : deux coups d'une cloche ronde
cl = debut(filt(ton(lis('note_church_bell'), 1.5), 'low', 3200))
z = np.zeros(int(3.6 * SR))
pose(z, bords(cl[:int(3.4 * SR)], .001, 1.6), 0)
pose(z, bords(cl[:int(2.4 * SR)], .001, 1.6), 1.15, .85)
ecris('chime_0', bords(z, .001, .6), -7)

# ---- le cafe : la vapeur de la machine, la main sur la vitre embuee
s = filt(filt(lis('swell_air'), 'high', 1100), 'low', 9000)
g = debut(filt(lis('coffee_machine_brew'), 'low', 2600), .05)[:int(2.6 * SR)]
z = np.zeros(int(2.7 * SR))
pose(z, norme(bords(s, .05, .4)), 0)
pose(z, norme(bords(g, .1, .6)), 0, .35)
ecris('steam_0', bords(z, .03, .9), -8)
for i, (n, k) in enumerate((('swipe_velvet', 1.05), ('swipe_glide', .95))):
    w = ton(lis(n), k)
    t = np.arange(len(w)) / SR
    peau = np.sin(2 * np.pi * np.cumsum(690 + 160 * np.sin(2 * np.pi * 2.1 * t + i) + 60 * filt(H.normal(size=len(w)), 'low', 25) * 20) / SR)
    env = np.convolve(abs(w), np.ones(900) / 900, 'same')
    ecris(f'wipe_{i}', bords(filt(norme(w) + .3 * norme(peau * env), 'low', 5200), .01, .12), -8)

# ---- la mouette : une plainte qui monte puis retombe, avec ses harmoniques, repetee en s'eteignant
def cri(f, d, raille=.25):
    t = np.arange(int(d * SR)) / SR
    u = t / d
    h = f * (1 + .42 * np.sin(np.pi * np.clip(u * 1.35, 0, 1)) - .18 * u) * (1 + .012 * np.sin(2 * np.pi * 31 * t))
    ph = 2 * np.pi * np.cumsum(h) / SR
    x = sum(a * np.sin(k * ph) for k, a in ((1, .5), (2, 1), (3, .7), (4, .42), (5, .2), (6, .1)))
    x *= 1 + raille * filt(H.normal(size=len(t)), 'low', 160) * 6
    x += .16 * filt(H.normal(size=len(t)), 'high', 2200)
    return x * np.minimum(1, u / .12) * np.minimum(1, (1 - u) / .35)


for i, notes in enumerate((((0, 760, .46, 1), (.52, 740, .30, .8), (.86, 720, .26, .62), (1.17, 700, .24, .45)), ((0, 700, .62, 1), (.78, 730, .34, .55)))):
    z = np.zeros(int(2.3 * SR))
    for t, f, d, v in notes:
        pose(z, cri(f, d), t, v)
    sec = z.copy()
    for t, v in ((.031, .22), (.074, .17), (.13, .12), (.21, .08), (.33, .05)):      # l'air du large
        pose(z, sec, t, v)
    ecris(f'gull_{i}', bords(filt(filt(z, 'low', 4800), 'high', 500), .004, .4), -8)
ecris('flap_0', bords(filt(debut(lis('wings_flap')), 'low', 5200), .005, .4), -6)

# ---- la foret : une branche secouee, des petites pattes
f = lis('step_leaves')
for i in range(2):
    z = np.zeros(int(1.5 * SR))
    for t in np.sort(H.uniform(0, .75, 9)):
        pose(z, ton(f, H.uniform(1.1, 1.7)), t, H.uniform(.35, 1) * (1 - t * .7))
    ecris(f'leaves_{i}', bords(filt(filt(z, 'high', 700), 'low', 8500), .02, .6), -9)
p = bords(debut(ton(lis('step_twigs'), 1.9))[:int(.07 * SR)], .001, .04)
z = np.zeros(int(1.1 * SR))
for k, t in enumerate(np.arange(0, .85, .062)):
    pose(z, ton(p, H.uniform(.9, 1.25)), t + H.uniform(0, .014), (.95 if k % 2 else .6) * (1 - t * .7))
ecris('scurry_0', bords(filt(z, 'high', 600), .001, .2), -10)

# ---- le vaisseau : un interrupteur, la radio qui repond
ecris('switch_0', bords(debut(lis('switch_panel'))[:int(.36 * SR)], .001, .08), -8)
z = np.zeros(int(1.3 * SR))
for t, f0, d in ((0, 880, .09), (.13, 1175, .09), (.30, 988, .07), (.40, 1318, .16)):
    u = np.arange(int(d * SR)) / SR
    pose(z, bords(np.sin(2 * np.pi * f0 * u) + .25 * np.sin(4 * np.pi * f0 * u), .006, .03), t, .8)
souffle = filt(filt(H.normal(size=len(z)), 'high', 900), 'low', 3200)
z += .05 * norme(souffle) * np.exp(-np.arange(len(z)) / SR * 3)
ecris('radio_0', bords(filt(filt(z, 'high', 420), 'low', 2900), .004, .5), -10)

# ---- l'atelier : l'helice lancee a la main, qui ralentit
T = 3.4
t = np.arange(int(T * SR)) / SR
tours = np.cumsum(2 * np.pi * 9.5 * np.exp(-t * .95)) / SR            # deux pales
souf = filt(filt(H.normal(size=len(t)), 'low', 900), 'high', 110)
z = norme(souf) * (.5 + .5 * np.cos(2 * tours)) ** 3 * np.exp(-t * .8)
pose(z, filt(lis('whoosh_spin'), 'low', 2400), 0, .5)
ecris('propeller_0', bords(z, .03, 1.2), -8)

# ---- la serre : une goutte dans la vasque
for i, n in enumerate(('water_drop', 'drip_plink')):
    x = debut(lis(n), .004)
    z = np.zeros(int(.9 * SR))
    for t, v in ((0, 1), (.09, .2), (.17, .12), (.29, .06)):
        pose(z, x, t, v)
    ecris(f'drip_{i}', bords(filt(z, 'low', 6500), .001, .3), -9)
