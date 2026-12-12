# Rectangles serrés (UV, origine en haut à gauche) du contenu de chaque cellule d'un atlas 3x3.
import bpy, sys
import numpy as np
argv = sys.argv[sys.argv.index("--") + 1:]
for path in argv:
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1][:, :, 3]
    n = 3 if "grass" not in path else 2
    cw, ch = w // n, h // n
    rects = []
    for r in range(n):
        for c in range(n):
            cell = a[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw]
            ys, xs = np.nonzero(cell > 0.5)
            if len(xs) == 0:
                rects.append(None)
                continue
            x0, x1 = c * cw + xs.min(), c * cw + xs.max() + 1
            y0, y1 = r * ch + ys.min(), r * ch + ys.max() + 1
            rects.append("Rect2(%.4f, %.4f, %.4f, %.4f)" % (x0 / w, y0 / h, (x1 - x0) / w, (y1 - y0) / h))
    print("RECTS", path.split("/")[-1], ", ".join(str(x) for x in rects))
