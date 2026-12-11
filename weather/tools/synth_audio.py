# Synthèse des sons météo (CC0, générés). Usage : python synth.py <dossier_sortie>
import sys, numpy as np
from scipy.signal import butter, sosfilt
from scipy.io import wavfile

SR = 44100
out = sys.argv[1]

def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], 'bandpass', fs=SR, output='sos'), x)
def lp(x, f, order=2):
    return sosfilt(butter(order, f, 'lowpass', fs=SR, output='sos'), x)
def hp(x, f, order=2):
    return sosfilt(butter(order, f, 'highpass', fs=SR, output='sos'), x)

def pink(rng, n):
    w = rng.standard_normal(n)
    f = np.fft.rfft(w)
    k = np.arange(len(f)); k[0] = 1
    return np.fft.irfft(f / np.sqrt(k), n)

def drops(rng, n, rate, fmin, fmax, dmin, dmax, amp_sigma=0.8):
    y = np.zeros(n)
    count = rng.poisson(rate * n / SR)
    pos = rng.integers(0, n, count)
    L = int(SR * dmax * 6)
    t = np.arange(L) / SR
    for p in pos:
        f = np.exp(rng.uniform(np.log(fmin), np.log(fmax)))
        d = rng.uniform(dmin, dmax)
        a = rng.lognormal(0, amp_sigma)
        # Goutte : chirp montant amorti (bulle d'air) + clic large bande.
        env = np.exp(-t / d)
        g = a * env * np.sin(2*np.pi*f*t*(1 + t*30)) 
        g[:8] += a * rng.standard_normal(8) * 0.6
        e = min(n - p, L)
        y[p:p+e] += g[:e]
    return y

def norm(x, peak):
    return x / np.max(np.abs(x)) * peak

def loopify(x, xfade):
    # x de longueur L + xfade : la fin est fondue dans le début -> boucle sans couture.
    L = len(x) - xfade
    w = np.linspace(0, 1, xfade)
    y = x[:L].copy()
    y[:xfade] = x[:xfade] * w + x[L:] * (1 - w)
    return y

def rain(seed, seconds, density, heavy):
    rng = np.random.default_rng(seed)
    xf = SR
    n = int(SR * seconds) + xf
    chans = []
    shared_hiss = pink(rng, n)
    for c in range(2):
        hiss = 0.6 * shared_hiss + 0.4 * pink(rng, n)
        hiss = bp(hiss, 500 if not heavy else 250, 9000)
        mod = 1 + 0.15 * lp(rng.standard_normal(n), 2.0, 1) * 40
        hiss *= np.clip(mod, 0.6, 1.4)
        d = drops(rng, n, density, 1800, 7000, 0.0015, 0.006)
        d = hp(d, 800)
        mix = hiss * (0.5 if heavy else 0.25) / np.std(hiss) + d * (0.35 if heavy else 0.6) / max(np.std(d), 1e-9)
        if heavy:
            thud = drops(rng, n, density * 0.08, 150, 600, 0.004, 0.012)
            mix += lp(thud, 1200) * 0.25 / max(np.std(thud), 1e-9)
            roar = lp(pink(rng, n), 900)
            mix += roar * 0.35 / np.std(roar)
        chans.append(loopify(mix, xf))
    y = np.stack(chans, 1)
    return norm(y, 0.7)

def thunder(seed, close):
    rng = np.random.default_rng(seed)
    secs = 11.0 if close else 13.0
    n = int(SR * secs)
    t = np.arange(n) / SR
    brown = np.cumsum(rng.standard_normal(n)); brown = hp(brown, 20)
    rumble = lp(brown, 180 if close else 110, 3)
    # Grondement roulant : plusieurs bouffées.
    env = np.zeros(n)
    k = rng.integers(5, 9)
    for i in range(k):
        c = rng.uniform(0.2, secs * 0.6) if not (close and i == 0) else 0.05
        w = rng.uniform(0.4, 2.2)
        a = rng.uniform(0.4, 1.0)
        env += a * np.exp(-0.5 * ((t - c) / w) ** 2)
    attack = 0.02 if close else 0.6
    env *= np.clip(t / attack, 0, 1) * np.exp(-t / (3.5 if close else 4.5))
    y = rumble / np.std(rumble) * env
    mid = bp(rng.standard_normal(n), 80, 900) * env * 0.25
    y += mid
    if close:
        # Claquement : bruit large bande très court, plusieurs craquements.
        crack = np.zeros(n)
        for j in range(rng.integers(3, 6)):
            s = int(SR * rng.uniform(0.0, 0.25))
            L = int(SR * rng.uniform(0.05, 0.25))
            seg = rng.standard_normal(L) * np.exp(-np.arange(L) / (SR * 0.04)) * rng.uniform(0.5, 1.0)
            crack[s:s+L] += seg[:max(0, min(L, n - s))]
        crack = hp(crack, 300)
        y += crack * 2.5 / max(np.std(crack[:SR // 2]), 1e-9) * 0.25
    fade = np.clip((secs - t) / 1.5, 0, 1)
    y *= fade
    y = norm(y, 0.9)
    st = np.stack([y, np.roll(y, 220) * 0.9 + y * 0.1], 1)
    return st

def save(name, y):
    wavfile.write(f"{out}/{name}.wav", SR, (np.clip(y, -1, 1) * 32767).astype(np.int16))

save("rain_light_loop", rain(11, 12.0, 350, False))
save("rain_heavy_loop", rain(12, 12.0, 4000, True))
save("thunder_close_0", thunder(21, True))
save("thunder_close_1", thunder(22, True))
save("thunder_far_0", thunder(31, False))
save("thunder_far_1", thunder(32, False))
print("ok")
