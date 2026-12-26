# /// script
# dependencies=["numpy","scipy","soundfile"]
# ///
"""La rafale du refuge : le vent hurle dans la fenetre et la neige gresille sur la vitre.

uv run refuge.py <dossier des rendus bruts> <assets/foley>
Bruts : `earshot make --sound wind/window -o wind_window.wav`, et wind/gale.
"""
import sys
from math import gcd

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

SR = 24000
B, O = (p.rstrip('/') + '/' for p in sys.argv[1:3])
H = np.random.default_rng(11)


def lis(n):
    x, r = sf.read(B + n + '.wav')
    x = x.mean(1) if x.ndim > 1 else x
    g = gcd(SR, r)
    return resample_poly(x, SR // g, r // g)


def filt(x, k, f, n=2):
    return sosfiltfilt(butter(n, f, k, fs=SR, output='sos'), x)


def fort(x, m):                            # le passage le plus venteux de m echantillons
    e = np.convolve(x ** 2, np.ones(m), 'valid')
    i = int(e.argmax())
    return x[i:i + m] / np.sqrt((x[i:i + m] ** 2).mean())


T = 3.4
m = int(T * SR)
u = np.arange(m) / m
houle = np.sin(np.pi * u ** .8) ** 1.6     # monte vite, retombe lentement, comme `foyer_rafale`
vent = .8 * fort(filt(lis('wind_window'), 'high', 140), m) + .6 * fort(filt(lis('wind_gale'), 'low', 2600), m)
# les flocons durs : une pluie de grains tres courts, plus dense au milieu
grains = np.zeros(m)
for t in H.uniform(0, m - 200, 900).astype(int):
    if H.random() < houle[t] ** 1.5:
        d = int(H.uniform(20, 90))
        grains[t:t + d] += H.normal(size=d) * np.exp(-np.arange(d) / (d / 4)) * H.uniform(.2, 1)
grains = filt(filt(grains, 'high', 2600), 'low', 9000)
x = vent * houle + 1.1 * grains / grains.std() * .22
x = np.tanh(x / 4)
k = int(.25 * SR)
x[-k:] *= np.linspace(1, 0, k) ** 2
x[:k // 8] *= np.linspace(0, 1, k // 8)
x *= 10 ** (-7 / 20) / abs(x).max()
sf.write(O + 'gust_0.wav', x, SR, subtype='PCM_16')
print(f'gust_0 {T} s, rms {20 * np.log10(np.sqrt((x ** 2).mean())):.1f} dB')
