"""Synthèse des sons du monstre (CC0, générés). Usage : python -I gen_monster_audio.py <dossier_sortie>"""
import sys
import os
import wave
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(1337)


def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], btype="band")
    return signal.lfilter(b, a, x)


def lp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), btype="low")
    return signal.lfilter(b, a, x)


def hp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), btype="high")
    return signal.lfilter(b, a, x)


def env_adsr(n, a, d, s_level, r):
    e = np.ones(n) * s_level
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    na = min(na, n)
    e[:na] = np.linspace(0, 1, na)
    if nd > 0:
        e[na:na + nd] = np.linspace(1, s_level, len(e[na:na + nd]))
    if nr > 0:
        e[-nr:] = e[-nr:] * np.linspace(1, 0, nr)
    return e


def smooth_noise(n, rate_hz, seed_scale=1.0):
    """Bruit lent (interpolé) entre -1 et 1."""
    pts = max(4, int(n / SR * rate_hz) + 2)
    ctrl = rng.uniform(-1, 1, pts) * seed_scale
    return np.interp(np.linspace(0, pts - 1, n), np.arange(pts), ctrl)


def osc_saw(freq):
    phase = np.cumsum(freq / SR)
    return 2.0 * (phase - np.floor(phase + 0.5))


def osc_pulse_train(freq, width=0.15):
    phase = np.cumsum(freq / SR) % 1.0
    return (phase < width).astype(float) * np.exp(-phase * 30.0)


def formant(x, freqs, bws, gains):
    out = np.zeros_like(x)
    for f, bw, g in zip(freqs, bws, gains):
        out += g * bp(x, max(30, f - bw / 2), min(SR / 2 - 100, f + bw / 2))
    return out


def norm(x, peak=0.9):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def write(path, x, peak=0.9):
    x = norm(x, peak)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# ---------------------------------------------------------------- respiration
def breath_loop():
    """Respiration rauque et humide, bouclable : inspiration sifflante, expiration grondante."""
    dur = 6.0
    n = int(dur * SR)
    t = t_axis(dur)
    out = np.zeros(n)
    # Inspiration (0.3 -> 2.0 s)
    def segment(start, length, kind):
        m = int(length * SR)
        s = int(start * SR)
        noise = rng.standard_normal(m)
        tt = np.arange(m) / SR
        shape = np.sin(np.pi * np.clip(tt / length, 0, 1)) ** 1.6
        if kind == "in":
            v = formant(noise, [700, 1500, 2600], [500, 700, 900], [1.0, 0.7, 0.35])
            # sifflement aigu de gorge
            v += 0.25 * bp(noise, 3200, 4200)
            fry = 0.4 + 0.6 * osc_pulse_train(38 + 8 * smooth_noise(m, 3), 0.4)
            v *= fry
            out[s:s + m] += v * shape * 0.8
        else:
            # Expiration : râle (vocal fry 28-45 Hz) + souffle grave + gargouillis
            f0 = 32 + 10 * smooth_noise(m, 2.0)
            pulses = osc_pulse_train(f0, 0.25)
            voiced = formant(pulses * 0.6 + noise * 0.25, [350, 900, 2100], [250, 400, 600], [1.0, 0.6, 0.25])
            gurgle = bp(noise, 150, 500) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * (11 + 5 * smooth_noise(m, 1.5)) * tt)))
            v = voiced * 1.2 + 0.35 * gurgle + 0.3 * bp(noise, 500, 1400)
            out[s:s + m] += v * shape
    segment(0.25, 1.7, "in")
    segment(2.2, 3.4, "out")
    out = np.tanh(out / (np.max(np.abs(out)) + 1e-9) * 1.8)
    # fondus aux bords pour une boucle propre
    f = int(0.05 * SR)
    out[:f] *= np.linspace(0, 1, f)
    out[-f:] *= np.linspace(1, 0, f)
    return out


# ---------------------------------------------------------------- cliquetis
def clicks(variant):
    """Rafales de claquements de gorge / craquements d'os, intervalles irréguliers."""
    dur = rng.uniform(0.9, 1.6)
    n = int(dur * SR)
    out = np.zeros(n)
    pos = int(0.02 * SR)
    count = 0
    base_f = [1700, 2300, 1300, 2800][variant % 4]
    while pos < n - int(0.08 * SR):
        m = int(0.03 * SR)
        imp = np.zeros(m)
        imp[0] = 1.0
        imp[1:6] = rng.uniform(-0.6, 0.6, 5)
        f = base_f * rng.uniform(0.8, 1.25)
        ring = bp(imp, f * 0.85, f * 1.15, 2) * 8
        ring += 0.4 * bp(imp, 300, 700) * 4  # corps creux
        ring *= np.exp(-np.arange(m) / SR * rng.uniform(90, 180))
        amp = rng.uniform(0.45, 1.0)
        out[pos:pos + m] += ring * amp
        count += 1
        # rythme saccadé : rafales rapides puis silence
        if rng.random() < 0.22:
            pos += int(rng.uniform(0.09, 0.22) * SR)
        else:
            pos += int(rng.uniform(0.018, 0.05) * SR)
    if variant >= 2:
        # craquement osseux (bruit crépitant)
        crack = rng.standard_normal(n) * (rng.random(n) < 0.004)
        out += bp(lp(crack, 5000), 600, 4000) * 3.0
    return out


# ---------------------------------------------------------------- pas
def step(variant):
    """Pas lourd : impact sourd + griffes qui raclent/claquent."""
    dur = 0.55
    n = int(dur * SR)
    t = t_axis(dur)
    f = 55 * rng.uniform(0.85, 1.2)
    thump = np.sin(2 * np.pi * f * t * (1 - 0.35 * t)) * np.exp(-t * 18)
    body = lp(rng.standard_normal(n), 400) * np.exp(-t * 30) * 2.0
    claw = np.zeros(n)
    for k in range(rng.integers(2, 4)):
        s = int(rng.uniform(0.0, 0.05) * SR)
        m = int(0.012 * SR)
        click = hp(rng.standard_normal(m), 3000) * np.exp(-np.arange(m) / SR * 400)
        claw[s:s + m] += click * rng.uniform(0.4, 0.8)
    scrape = bp(rng.standard_normal(n), 1800, 5000) * np.exp(-t * 14) * (t > 0.03) * 0.25
    if variant % 2 == 1:
        scrape *= 2.2
    return thump * 1.0 + body * 0.6 + claw * 0.9 + scrape


# ---------------------------------------------------------------- cri de charge
def scream():
    """Cri strident : voix désaccordées qui montent puis vacillent, saturées, avec grondement sous-harmonique."""
    dur = 2.4
    n = int(dur * SR)
    t = t_axis(dur)
    pitch = 260 + 900 * (1 - np.exp(-t * 7)) - 120 * np.clip(t - 1.4, 0, None)
    vib = 1 + 0.035 * np.sin(2 * np.pi * 7.5 * t) + 0.05 * smooth_noise(n, 18)
    voices = np.zeros(n)
    for det in [0.97, 1.0, 1.013, 1.5, 0.502]:
        g = 0.5 if det in (1.5, 0.502) else 1.0
        voices += g * osc_saw(pitch * vib * det)
    breath = rng.standard_normal(n)
    src = voices + 0.6 * breath
    v = formant(src, [900, 2400, 3400, 4600], [500, 700, 900, 1200], [0.9, 1.0, 0.6, 0.35])
    growl = osc_saw(70 + 15 * smooth_noise(n, 8)) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t))
    growl = lp(growl, 600) * 0.9
    x = v + growl
    x = np.tanh(norm(x) * 3.0)
    e = env_adsr(n, 0.04, 0.3, 0.8, 0.7)
    return x * e


# ---------------------------------------------------------------- attaque
def attack():
    """Rugissement à bout portant + craquements humides + impact."""
    dur = 2.8
    n = int(dur * SR)
    t = t_axis(dur)
    pitch = 110 + 60 * np.exp(-t * 2.5) + 20 * smooth_noise(n, 10)
    roar_src = osc_saw(pitch) + osc_saw(pitch * 1.01) + 0.8 * rng.standard_normal(n)
    roar = formant(roar_src, [500, 1100, 2500], [400, 600, 900], [1.0, 0.8, 0.4])
    roar = np.tanh(norm(roar) * 4.0) * env_adsr(n, 0.02, 0.4, 0.7, 1.2)
    # impact
    hit = np.sin(2 * np.pi * 45 * t) * np.exp(-t * 9) * 1.4
    hit += lp(rng.standard_normal(n), 900) * np.exp(-t * 25) * 2.0
    # craquements humides
    crunch = np.zeros(n)
    for _ in range(14):
        s = int(rng.uniform(0.05, 1.4) * SR)
        m = int(rng.uniform(0.02, 0.08) * SR)
        if s + m >= n:
            continue
        burst = bp(rng.standard_normal(m), 400, 3500) * np.exp(-np.arange(m) / SR * 60)
        crunch[s:s + m] += burst * rng.uniform(0.6, 1.4)
    # screech aigu bref en tête
    sp = 1400 + 800 * np.exp(-t * 6)
    screech = formant(osc_saw(sp), [2500, 3800], [800, 1000], [1, 0.6]) * np.exp(-t * 3) * 0.6
    return roar * 0.9 + hit + crunch * 0.8 + screech


# ---------------------------------------------------------------- râle d'observation
def stare_growl():
    """Râle guttural grave et prolongé (quand il observe), bouclable."""
    dur = 4.0
    n = int(dur * SR)
    t = t_axis(dur)
    f0 = 24 + 6 * smooth_noise(n, 1.5)
    pulses = osc_pulse_train(f0, 0.3)
    x = formant(pulses + 0.15 * rng.standard_normal(n), [180, 420, 1100], [120, 250, 500], [1, 0.8, 0.3])
    x *= 0.6 + 0.4 * (0.5 + 0.5 * np.sin(2 * np.pi * 0.5 * t)) ** 2
    x = np.tanh(norm(x) * 2.0)
    f = int(0.3 * SR)
    x[:f] *= np.linspace(0, 1, f)
    x[-f:] *= np.linspace(1, 0, f)
    return x


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    write(os.path.join(out_dir, "breath_loop.wav"), breath_loop(), 0.8)
    for i in range(4):
        write(os.path.join(out_dir, f"click_{i + 1}.wav"), clicks(i), 0.85)
    for i in range(4):
        write(os.path.join(out_dir, f"step_{i + 1}.wav"), step(i), 0.9)
    write(os.path.join(out_dir, "scream.wav"), scream(), 0.95)
    write(os.path.join(out_dir, "attack.wav"), attack(), 0.97)
    write(os.path.join(out_dir, "stare_growl.wav"), stare_growl(), 0.8)
    print("ok")


if __name__ == "__main__":
    main()
