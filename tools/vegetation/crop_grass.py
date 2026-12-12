# Découpe les touffes d'herbe de l'atlas grass_medium_01 (Poly Haven) en un atlas 2x2 de cellules 512x256.
# blender -b --factory-startup -P crop_grass.py -- <dir> <out_prefix>
import bpy, sys
import numpy as np
argv = sys.argv[sys.argv.index("--") + 1:]
d, out_prefix = argv[0], argv[1]

def load(name, noncolor):
    img = bpy.data.images.load(d + "/" + name)
    if noncolor:
        img.colorspace_settings.name = 'Non-Color'
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # ligne 0 = haut
    return px

alpha = load("grass_medium_01_alpha_1k.png", True)[:, :, 0]
diff = load("grass_medium_01_dry_diff_1k.jpg", False)
nor = load("grass_medium_01_nor_gl_1k.jpg", True)
# Boîtes approximatives (x0, y0, x1, y1), origine en haut à gauche, affinées par l'alpha.
boxes = [(210, 770, 510, 898), (600, 770, 822, 874), (255, 912, 512, 1000), (588, 880, 812, 1016)]
CW, CH = 512, 256
atlas_c = np.zeros((CH * 2, CW * 2, 4), dtype=np.float32)
atlas_n = np.zeros((CH * 2, CW * 2, 4), dtype=np.float32)
for i, (x0, y0, x1, y1) in enumerate(boxes):
    a = alpha[y0:y1, x0:x1]
    ys, xs = np.nonzero(a > 0.5)
    bx0, bx1, by0, by1 = x0 + xs.min(), x0 + xs.max() + 1, y0 + ys.min(), y0 + ys.max() + 1
    bw, bh = bx1 - bx0, by1 - by0
    s = min(CW / bw, CH / bh) * 0.98
    tw, th = int(bw * s), int(bh * s)
    # Échantillonnage au plus proche (agrandissement modeste).
    yi = (by0 + (np.arange(th) + 0.5) / s).astype(int).clip(0, 1023)
    xi = (bx0 + (np.arange(tw) + 0.5) / s).astype(int).clip(0, 1023)
    cx, cy = (i % 2) * CW, (i // 2) * CH
    ox = cx + (CW - tw) // 2
    oy = cy + CH - th  # touffe posée en bas de la cellule
    atlas_c[oy:oy + th, ox:ox + tw, :3] = diff[yi][:, xi, :3]
    atlas_c[oy:oy + th, ox:ox + tw, 3] = alpha[yi][:, xi]
    atlas_n[oy:oy + th, ox:ox + tw, :3] = nor[yi][:, xi, :3]
    atlas_n[oy:oy + th, ox:ox + tw, 3] = alpha[yi][:, xi]
    print("CLUMP", i, bw, bh)

def save(arr, name, noncolor):
    img = bpy.data.images.new(name, arr.shape[1], arr.shape[0], alpha=True)
    if noncolor:
        img.colorspace_settings.name = 'Non-Color'
    img.pixels = arr[::-1].ravel()
    img.filepath_raw = out_prefix + "_" + name + ".png"
    img.file_format = 'PNG'
    img.save()

save(atlas_c, "albedo", False)
save(atlas_n, "normal", True)
print("GRASS_DONE")
