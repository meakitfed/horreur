"""Textures dérivées (CC0) : lattes apparentes et plâtre arraché sur lattes.
Sources : raw_wooden_floor_01 et white_stucco (Poly Haven, CC0). Tuile 0,5 m."""
import os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from wallpapers import periodic_noise, ss, normal_from_height, write_import, N

T = "C:/Users/natha/Documents/Godot/Workspace/horreur/assets/library/textures"


def load(rel, mode="RGB"):
    return np.asarray(Image.open(f"{T}/{rel}").convert(mode), np.float32) / 255.0


rng = np.random.default_rng(77)
wood = load("floor_wood/raw_wooden_floor_01/raw_wooden_floor_01_diff_2k.jpg")
wood_arm = load("floor_wood/raw_wooden_floor_01/raw_wooden_floor_01_arm_2k.jpg")
pl = load("plaster/white_stucco/white_stucco_diff_2k.jpg") * np.array([0.92, 0.88, 0.8], np.float32)
pl_arm = load("plaster/white_stucco/white_stucco_arm_2k.jpg")

K = 11
period = N / K
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
row = np.floor(yy / period).astype(int)
ty = (yy % period) / period          # 0..1 dans une période
lath_h = 0.78
in_lath = ss(0.0, 0.02, ty) * ss(lath_h, lath_h - 0.02, ty)
# profil arrondi des lattes
prof = np.maximum(np.sin(np.clip(ty / lath_h, 0, 1) * np.pi), 0) ** 0.35 * in_lath

alb = np.zeros((N, N, 3), np.float32)
rough = np.zeros((N, N), np.float32)
joint = np.zeros((N, N), np.float32)
for r in range(K):
    m = row == r
    off = rng.integers(0, N)
    voff = rng.integers(0, N)
    src = np.roll(np.roll(wood, off, 1), voff, 0)
    tint = np.array([1, 1, 1], np.float32) * rng.uniform(0.75, 1.05) * np.array([1.0, rng.uniform(0.93, 1.0), rng.uniform(0.85, 1.0)], np.float32)
    alb[m] = src[m] * tint
    rough[m] = np.roll(np.roll(wood_arm[..., 1], off, 1), voff, 0)[m]
    jx = rng.uniform(0, N)
    dj = np.abs(((xx - jx + N / 2) % N) - N / 2)
    joint[m] = ss(5, 1, dj)[m]
    # clous près du joint
    for dy in (0.3, 0.55):
        cy = (r + dy) * period
        for side in (-14, 14):
            d = np.sqrt(((xx - (jx + side) + N / 2) % N - N / 2) ** 2 + (yy - cy) ** 2)
            joint = np.maximum(joint, ss(6, 3, d) * (row == r))

# fond : cavité sombre avec clés de plâtre qui débordent entre les lattes
keys = ss(0.9, 1.5, periodic_noise(rng, 45, 3.0)) * (1 - in_lath)
back = np.array([0.08, 0.07, 0.06], np.float32)
alb_l = alb * in_lath[..., None] + back * (1 - in_lath)[..., None]
alb_l = alb_l * (1 - keys[..., None]) + pl * 0.8 * keys[..., None]
alb_l *= (1 - 0.6 * joint)[..., None]
dirt = ss(-0.5, 2, periodic_noise(rng, 300, 3))
alb_l *= (1 - 0.25 * dirt)[..., None]
h_l = prof * 4 + keys * 2.5 + periodic_noise(rng, 3, 2) * 0.15 * in_lath - 3 * joint * in_lath
ao_l = 0.35 + 0.65 * np.clip(in_lath + keys * 0.6, 0, 1)
rough_l = np.where(in_lath > 0.5, np.clip(rough + 0.05, 0, 1), 0.95)


def save(name, alb, h, ao, rgh, strength):
    d = f"{T}/damage/{name}"
    os.makedirs(d, exist_ok=True)
    arm = np.stack([np.clip(ao, 0, 1), np.clip(rgh, 0.3, 1), np.zeros_like(ao)], -1)
    for k, arr, q in (("diff", alb, 90), ("nor_gl", normal_from_height(h, strength), 93), ("arm", arm, 90)):
        p = f"{d}/{name}_{k}_2k.jpg"
        Image.fromarray((np.clip(np.nan_to_num(arr), 0, 1) * 255 + 0.5).astype(np.uint8)).save(p, quality=q, optimize=True)
        write_import(p)
    print("ok", name)


save("lath_exposed", alb_l, h_l, ao_l, rough_l, 1.2)

# plâtre arraché par plaques : trous qui découvrent les lattes
hole_n = periodic_noise(rng, 220, 3.0) + 0.2 * periodic_noise(rng, 40, 2.5)
thr = 0.7
hole = ss(thr, thr + 0.04, hole_n)
rim = ss(thr - 0.25, thr, hole_n) * (1 - hole)
alb_p = pl * (1 - hole[..., None]) + alb_l * hole[..., None]
alb_p *= (1 - 0.35 * rim)[..., None]
h_p = (1 - hole) * 9 + hole * h_l - rim * 2
ao_p = (1 - hole) * (1 - 0.3 * rim) * pl_arm[..., 0] + hole * ao_l * 0.8
rough_p = (1 - hole) * pl_arm[..., 1] + hole * rough_l
save("lath_plaster_broken", alb_p, h_p, ao_p, rough_p, 1.2)
