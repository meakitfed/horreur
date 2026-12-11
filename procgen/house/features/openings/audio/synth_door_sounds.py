# Synthèse des sons de portes (grincements, loquet, fermeture, choc) : aucun enregistrement,
# donc aucune licence à créditer (œuvre originale, CC0). Relancer pour régénérer les .wav :
#   python synth_door_sounds.py
# Grincement = frottement « stick-slip » : un train d'impulsions dont la fréquence glisse et
# tremble (le bois qui accroche puis lâche), filtré par quelques modes résonants du battant.
import numpy as np
import wave
import os

SR = 22050
OUT = os.path.dirname(os.path.abspath(__file__))


def save(name, x):
    x = x / (np.max(np.abs(x)) + 1e-9) * 0.7
    data = (x * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def modes(n, freqs, decays, gains):
    t = np.arange(n) / SR
    ir = np.zeros(n)
    for f, d, g in zip(freqs, decays, gains):
        ir += g * np.sin(2 * np.pi * f * t) * np.exp(-t / d)
    return ir


def smooth_noise(rng, n, rate):
    k = max(2, int(n / SR * rate) + 2)
    pts = rng.standard_normal(k)
    return np.interp(np.linspace(0, k - 1, n), np.arange(k), pts)


def creak(seed, dur, f0, f1, wobble, body):
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Fréquence des accrochages : glissement + tremblement lent + saccades.
    f = np.linspace(f0, f1, n) * (1.0 + wobble * smooth_noise(rng, n, 6.0)) * (1.0 + 0.04 * smooth_noise(rng, n, 40.0))
    f = np.clip(f, 25.0, 900.0)
    phase = np.cumsum(f / SR)
    pulses = np.zeros(n)
    idx = np.nonzero(np.diff(np.floor(phase)) > 0)[0]
    amp = np.abs(1.0 + 0.5 * smooth_noise(rng, n, 9.0))
    pulses[idx] = amp[idx] * (0.6 + 0.4 * rng.random(idx.size))
    ir = modes(int(SR * 0.05), body, [0.012, 0.008, 0.005, 0.004], [1.0, 0.7, 0.45, 0.3])
    x = np.convolve(pulses, ir)[:n]
    x += 0.02 * rng.standard_normal(n) * amp
    env = np.minimum(1.0, t / 0.06) * np.minimum(1.0, (dur - t) / 0.18)
    env *= np.clip(0.55 + 0.45 * smooth_noise(rng, n, 3.0), 0.15, 1.2)
    return x * env


def click(seed, dur=0.09, freqs=(2300, 3900, 6100)):
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    x = np.zeros(n)
    for k, off in enumerate([0.0, 0.018 + 0.01 * rng.random()]):
        i0 = int(off * SR)
        m = n - i0
        ir = modes(m, [f * (1 + 0.05 * rng.standard_normal()) for f in freqs], [0.006, 0.004, 0.003], [1.0, 0.6, 0.4])
        burst = rng.standard_normal(m) * np.exp(-np.arange(m) / (SR * 0.002))
        x[i0:] += (ir + 0.4 * burst) * (1.0 if k == 0 else 0.6)
    return x


def thump(seed, dur, f_low, latch):
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f_low * t * (1 - 0.2 * t)) * np.exp(-t / 0.07)
    x += 0.5 * np.sin(2 * np.pi * f_low * 2.7 * t) * np.exp(-t / 0.04)
    noise = rng.standard_normal(n) * np.exp(-t / 0.015)
    x += 0.6 * np.convolve(noise, np.ones(4) / 4, mode="same")
    if latch:
        c = click(seed + 7, 0.09)
        i0 = int(0.012 * SR)
        x[i0:i0 + c.size] += 0.35 * c[: n - i0]
    return x


save("creak_0", creak(11, 1.3, 70, 210, 0.25, [520, 1150, 1900, 3100]))
save("creak_1", creak(23, 1.6, 140, 60, 0.35, [430, 980, 1700, 2600]))
save("creak_2", creak(37, 1.1, 180, 320, 0.2, [610, 1350, 2200, 3500]))
save("creak_3", creak(41, 1.8, 50, 120, 0.45, [380, 860, 1500, 2400]))
save("latch", click(5))
save("close", thump(3, 0.35, 95, True))
save("bump", thump(9, 0.22, 70, False))
