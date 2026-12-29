"""Sons du chien : blender -b --factory-startup --python sons.py -- <dossier des sources> <dossier de sortie>
Sources (OpenGameArt, voir assets/CREDITS.md) découpées, mises en mono 44,1 kHz, normalisées, en ogg."""
import os
import sys
import aud
import numpy as np

HZ = 44100
# sortie : (fichier source, début s, fin s ou None, vitesse)
SONS = {
    "bark_1": ("e/dog_barking_mono.wav", 0.0, 0.30, 1.0),
    "bark_2": ("e/dog_barking_mono.wav", 0.47, 0.82, 1.0),
    "bark_3": ("e/dog_barking_mono.wav", 1.07, 1.47, 1.0),
    "bark_4": ("e/dog_barking_mono.wav", 1.62, None, 1.0),
    "growl_1": ("b/dog/dog-growl.flac", 0.0, None, 0.85),
    "growl_2": ("b/dog/dog-grumble.flac", 0.0, None, 0.8),
    "growl_3": ("c/dog-frieda-grunt-96khz-01.flac", 0.0, None, 0.8),
    "snarl_1": ("b/dog/dog-snarl.flac", 0.0, None, 0.95),
    "whine_1": ("a/Dog/Sad Dog 1.wav", 0.0, None, 1.0),
    "whine_2": ("a/Dog/Sad Dog.wav", 0.0, None, 1.0),
    "howl_1": ("a/Dog/Sad Dog.wav", 0.0, None, 0.62),
    "yelp_1": ("e/dog_barking_mono.wav", 0.47, 0.82, 1.5),
} | {f"pant_{i + 1}": (f"f/{i}.ogg", 0.0, None, 1.0) for i in range(8)}


def main():
    src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
    os.makedirs(dst, exist_ok=True)
    for nom, (fichier, a, b, vitesse) in SONS.items():
        s = aud.Sound.file(os.path.join(src, fichier))
        hz = s.specs[0]
        d = s.data().mean(axis=1)[int(a * hz):int(b * hz) if b else None]
        n = int(len(d) * HZ / hz / vitesse)
        d = np.interp(np.linspace(0, len(d) - 1, n), np.arange(len(d)), d)
        f = int(HZ * 0.008)
        d[:f] *= np.linspace(0, 1, f)
        d[-f * 3:] *= np.linspace(1, 0, f * 3)
        d *= 0.85 / max(np.abs(d).max(), 1e-6)
        son = aud.Sound.buffer(d.astype(np.float32).reshape(-1, 1), HZ)
        son.write(os.path.join(dst, nom + ".ogg"), HZ, 1, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 96000)
        print("SON", nom, round(n / HZ, 2))


main()
