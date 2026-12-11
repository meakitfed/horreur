"""Papiers peints générés pour le projet (CC0) : motifs anciens + vieillissement, tuilables.
Une tuile = un lé de 0,53 m x 0,53 m (raccord à x = 0). Produit diff / nor_gl / arm en 2048."""
import os, math
import numpy as np
from PIL import Image

N = 2048
LIB = "C:/Users/natha/Documents/Godot/Workspace/horreur/assets/library/textures/wallpaper"
IMPORT_TMPL = open(os.path.join(os.path.dirname(__file__), "import_tmpl.txt"), encoding="utf-8").read()

yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)


def periodic_noise(rng, scale_px: float, power: float = 2.0) -> np.ndarray:
    """Bruit tuilable par filtrage FFT d'un bruit blanc (spectre ~ 1/f^power autour de scale_px)."""
    w = rng.standard_normal((N, N)).astype(np.float32)
    f = np.fft.fftfreq(N).astype(np.float32)
    fx, fy = np.meshgrid(f, f)
    r = np.sqrt(fx * fx + fy * fy) + 1e-6
    f0 = 1.0 / scale_px
    filt = 1.0 / (1.0 + (r / f0) ** power)
    filt[0, 0] = 0
    out = np.real(np.fft.ifft2(np.fft.fft2(w) * filt))
    out = (out - out.mean()) / (out.std() + 1e-6)
    return out.astype(np.float32)


def ss(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a * (1 - t) + b * t


def col(hexs: str) -> np.ndarray:
    return np.array([int(hexs[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def half_drop(cols: int, rows: int):
    cw, ch = N / cols, N / rows
    c = np.floor(xx / cw)
    y2 = (yy + (c % 2) * ch * 0.5) % N
    u = ((xx % cw) / cw) * 2 - 1
    v = ((y2 % ch) / ch) * 2 - 1
    return u, v, 2.0 / min(cw, ch) * 2.0


# --- motifs : renvoient (masque encre 1, masque encre 2) dans [0,1]

def damask():
    u, v, e = half_drop(4, 3)
    a = np.abs(u)
    # flamme centrale
    prof = 0.34 * np.maximum(np.sin(np.clip((v + 0.95) / 1.7, 0, 1) * math.pi), 0) ** 1.3 * (1 - 0.35 * v)
    f1 = ss(e, -e, a - prof)
    hole = ss(e, -e, a - prof * 0.45) * ss(e, -e, np.abs(v + 0.05) - 0.45)
    # volutes latérales
    r = np.sqrt((a - 0.55) ** 2 + (v - 0.25) ** 2)
    ring = ss(e, -e, np.abs(r - 0.2) - 0.045) * (v < 0.42)
    r2 = np.sqrt((a - 0.62) ** 2 + (v + 0.45) ** 2)
    ring2 = ss(e, -e, np.abs(r2 - 0.13) - 0.035) * (a > 0.5)
    # rosace basse
    th = np.arctan2(v + 0.68, u)
    rr = np.sqrt(u * u + (v + 0.68) ** 2)
    rose = ss(e, -e, rr - 0.2 * (0.55 + 0.45 * np.abs(np.cos(2.5 * th))))
    # feuilles
    lf = ss(e, -e, ((a - 0.3) / 0.22) ** 2 + ((v - 0.78) / 0.09) ** 2 - 1)
    # petits losanges aux coins
    dia = ss(e, -e, (np.abs(a - 1) + np.abs(np.abs(v) - 1)) - 0.12)
    m1 = np.clip(f1 * (1 - hole) + ring + ring2 + rose + lf, 0, 1)
    m2 = np.clip(dia + hole * 0.0, 0, 1)
    return m1, m2


def stripes():
    period = N / 6  # 6 bandes par lé
    t = (xx % period) / period
    w1 = ss(0.0, 0.004, t) * ss(0.42, 0.416, t)          # bande large
    pin = ss(0.47, 0.474, t) * ss(0.485, 0.481, t) + ss(0.515, 0.519, t) * ss(0.53, 0.526, t)
    # motif fin dans la bande : petits points
    u, v, e = half_drop(24, 48)
    dots = ss(e, -e, np.sqrt(u * u + v * v) - 0.22) * ss(0.56, 0.6, t) * ss(0.92, 0.88, t)
    return np.clip(w1, 0, 1), np.clip(pin + dots, 0, 1)


def floral(rng):
    m1 = np.zeros((N, N), np.float32)
    m2 = np.zeros((N, N), np.float32)
    g = 9
    cell = N / g
    P = 140
    py, px = np.mgrid[-P:P, -P:P].astype(np.float32)
    for i in range(g):
        for j in range(g):
            cx = (i + 0.5 + rng.uniform(-0.28, 0.28)) * cell + (j % 2) * cell * 0.5
            cy = (j + 0.5 + rng.uniform(-0.28, 0.28)) * cell
            R = rng.uniform(26, 38)
            ph = rng.uniform(0, math.tau)
            th = np.arctan2(py, px)
            rr = np.sqrt(px * px + py * py)
            petals = ss(1.2, -1.2, rr - R * (0.55 + 0.45 * np.abs(np.cos(2.5 * th + ph))))
            center = ss(1.2, -1.2, rr - R * 0.22)
            leaves = np.zeros_like(rr)
            for k in range(2):
                a = ph + rng.uniform(0, math.tau)
                d = R * 1.25
                lx, ly = px - math.cos(a) * d, py - math.sin(a) * d
                ca, sa = math.cos(a), math.sin(a)
                qx, qy = lx * ca + ly * sa, -lx * sa + ly * ca
                leaves = np.maximum(leaves, ss(0.06, -0.06, (qx / (R * 0.75)) ** 2 + (qy / (R * 0.3)) ** 2 - 1))
                stem = ss(1.0, -1.0, np.abs(qx * 0 + (-px * sa + py * ca)) - 1.6) * ss(1, -1, (px * ca + py * sa) - d) * ((px * ca + py * sa) > 0)
                leaves = np.maximum(leaves, stem)
            iy = (np.arange(-P, P) + int(cy)) % N
            ix = (np.arange(-P, P) + int(cx)) % N
            sub1 = m1[np.ix_(iy, ix)]
            sub2 = m2[np.ix_(iy, ix)]
            m1[np.ix_(iy, ix)] = np.maximum(sub1, petals * (1 - center))
            m2[np.ix_(iy, ix)] = np.maximum(sub2, np.maximum(leaves * (1 - petals), center))
    return m1, m2


def trellis():
    k = 7  # losanges par lé
    p = N / k
    a = ((xx + yy) % p) / p
    b = ((xx - yy) % p) / p
    da = np.minimum(a, 1 - a) * p
    db = np.minimum(b, 1 - b) * p
    lines = np.maximum(ss(4.5, 3.0, da), ss(4.5, 3.0, db))
    # quatre-feuilles au centre des losanges
    u = ((xx % p) / p) * 2 - 1
    v = ((yy % p) / p) * 2 - 1
    th = np.arctan2(v, u)
    rr = np.sqrt(u * u + v * v)
    e = 2.0 / p * 2
    quat = ss(e, -e, rr - 0.3 * (0.6 + 0.4 * np.abs(np.cos(2 * th))))
    dot = ss(e, -e, np.sqrt((np.abs(u) - 1) ** 2 + (np.abs(v)) ** 2) - 0.09)
    return np.clip(lines + dot, 0, 1), quat


def medallion():
    u, v, e = half_drop(3, 3)
    rr = np.sqrt(u * u + v * v)
    th = np.arctan2(v, u)
    outer = ss(e, -e, np.abs(rr - 0.62) - 0.035)
    scallop = ss(e, -e, np.abs(rr - 0.5 - 0.04 * np.cos(12 * th)) - 0.02)
    star = ss(e, -e, rr - 0.32 * (0.5 + 0.5 * np.abs(np.cos(4 * th)) ** 3))
    corner = ss(e, -e, np.sqrt((np.abs(u) - 1) ** 2 + (np.abs(v) - 1) ** 2) - 0.25 * (0.6 + 0.4 * np.abs(np.cos(3 * np.arctan2(np.abs(v) - 1, np.abs(u) - 1)))))
    return np.clip(outer + star, 0, 1), np.clip(scallop + corner, 0, 1)


DESIGNS = [
    # id, motif, fond, encre1, encre2, état, tags supplémentaires
    ("wp_damask_sage", "damask", "8d977a", "5f6b52", "c9c3a0", "worn", "room:living room:dining room:hall style:bourgeois tone:mid"),
    ("wp_damask_oxblood", "damask", "6e2a26", "4a1a18", "a8845a", "damaged", "room:dining room:study style:bourgeois tone:dark"),
    ("wp_stripes_ochre", "stripes", "d8c79a", "b89a5a", "7a5a3a", "worn", "room:bedroom room:hall room:living style:bourgeois tone:light"),
    ("wp_stripes_blue", "stripes", "b9c2c3", "7d8f99", "4a5560", "damaged", "room:bedroom room:study style:modest tone:light"),
    ("wp_floral_rose", "floral", "e2d6bd", "b06e6a", "6f7f5a", "worn", "room:bedroom room:living style:modest tone:light"),
    ("wp_floral_dusk", "floral", "3e4547", "8a6d74", "5d6b55", "ruined", "room:bedroom room:hall style:modest tone:dark"),
    ("wp_trellis_green", "trellis", "cfd0b6", "5d6e4d", "a35d4c", "worn", "room:kitchen room:hall room:bedroom style:rural tone:light"),
    ("wp_medallion_gold", "medallion", "4b4a3a", "8e7a48", "6a6450", "damaged", "room:living room:study room:dining style:bourgeois tone:dark"),
]

STATE_AGE = {"clean": 0.2, "worn": 0.55, "damaged": 0.8, "ruined": 1.0}


def normal_from_height(h: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def write_import(path):
    with open(path + ".import", "w", encoding="utf-8", newline="\n") as f:
        f.write(IMPORT_TMPL.format(normal=1 if "_nor_" in path else 2, limit=2048))


def build(i, d):
    wid, motif, bg, c1, c2, state, _tags = d
    rng = np.random.default_rng(1000 + i)
    m1, m2 = {"damask": damask, "stripes": stripes, "floral": lambda: floral(rng), "trellis": trellis, "medallion": medallion}[motif]()
    age = STATE_AGE[state]
    # défauts d'impression : l'encre ne couvre pas parfaitement
    ink_n = periodic_noise(rng, 6, 2.5)
    m1 = np.clip(m1 * (0.88 + 0.12 * ss(-1.5, 0.5, ink_n)), 0, 1)
    m2 = np.clip(m2 * (0.85 + 0.15 * ss(-1.5, 0.5, ink_n)), 0, 1)
    alb = np.ones((N, N, 3), np.float32) * col(bg)
    alb = mix(alb, col(c1), m1)
    alb = mix(alb, col(c2), m2)
    # grain du papier et marbrures de fond
    grain = periodic_noise(rng, 2, 2.0)
    mott = periodic_noise(rng, 180, 2.5)
    alb *= (1 + 0.025 * grain + 0.03 * mott)[..., None]
    # jaunissement / décoloration
    lumi = alb.mean(-1, keepdims=True)
    alb = mix(alb, lumi * col("e8d7a8") * 1.05, np.full((N, N), 0.25 * age, np.float32))
    # taches d'eau tuilables avec auréole
    st = periodic_noise(rng, 260, 3.0) + 0.5 * periodic_noise(rng, 60, 2.5)
    thr = 1.6 - 1.0 * age
    stain = ss(thr, thr + 0.35, st)
    rim = ss(thr - 0.05, thr + 0.02, st) * ss(thr + 0.12, thr + 0.03, st)
    brown = col("6b5536")
    alb = mix(alb, alb * brown * 1.6, stain * 0.32 * age)
    alb = mix(alb, alb * 0.55, rim * 0.6 * age)
    # moisissures (piqûres sombres en grappes)
    mold_zone = ss(0.6, 1.6, periodic_noise(rng, 120, 3.0)) * age
    speck = ss(1.6, 2.6, periodic_noise(rng, 1.5, 1.5))
    mold = np.clip(mold_zone * speck * 1.5, 0, 1)
    alb = mix(alb, col("2b2e25"), mold * 0.8)
    # salissure générale
    dirt = ss(-0.5, 2.0, periodic_noise(rng, 400, 3)) * 0.15 * age
    alb *= (1 - dirt)[..., None]
    # raccord du lé (x = 0) : léger décollement et assombrissement
    sx = np.minimum(xx, N - xx)
    seam = ss(6, 0, sx)
    lift = ss(40, 0, sx) * ss(-0.3, 1.2, periodic_noise(rng, 300, 3)) * age
    alb *= (1 - 0.25 * seam)[..., None]
    alb = np.nan_to_num(np.clip(alb, 0, 1))
    # hauteur : encre légèrement en relief, grain, cloques
    blist = ss(0.8, 1.8, periodic_noise(rng, 25, 2.5)) * stain * age
    h = 0.6 * m1 + 0.4 * m2 + 0.35 * grain + 2.5 * blist + 6.0 * lift + 1.5 * seam
    nor = normal_from_height(h, 0.35)
    rough = 0.78 - 0.14 * m1 * (motif in ("damask", "medallion")) - 0.06 * m2 + 0.08 * stain + 0.1 * mold + 0.02 * grain
    ao = 1 - 0.35 * seam - 0.2 * mold - 0.1 * rim
    arm = np.stack([np.clip(ao, 0, 1), np.clip(rough, 0.3, 1), np.zeros_like(ao)], -1)
    dst = f"{LIB}/{wid}"
    os.makedirs(dst, exist_ok=True)
    for name, arr, q in (("diff", alb, 90), ("nor_gl", nor, 93), ("arm", arm, 90)):
        p = f"{dst}/{wid}_{name}_2k.jpg"
        Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)).save(p, quality=q, optimize=True)
        write_import(p)
    print("ok", wid)


if __name__ == "__main__":
    import sys
    only = sys.argv[1:] if len(sys.argv) > 1 else None
    for i, d in enumerate(DESIGNS):
        if only is None or d[0] in only:
            build(i, d)
