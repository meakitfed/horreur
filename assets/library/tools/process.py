"""Copie les assets téléchargés dans assets/library/ (JPEG recompressés, ORM regroupé),
écrit les .import (VRAM + mipmaps), et produit credits.json pour CREDITS.md."""
import json, os, sys, shutil, glob
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from manifest import TEX, MOD

DL = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "dl"))
LIB = "C:/Users/natha/Documents/Godot/Workspace/horreur/assets/library"
OUT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "out"))
os.makedirs(OUT, exist_ok=True)

IMPORT_TMPL = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=true
process/size_limit={limit}
detect_3d/compress_to=0
"""


def write_import(img_path: str, limit: int = 2048):
    normal = 1 if "_nor_" in os.path.basename(img_path) else 2
    with open(img_path + ".import", "w", encoding="utf-8", newline="\n") as f:
        f.write(IMPORT_TMPL.format(normal=normal, limit=limit))


def save_jpg(im: Image.Image, path: str):
    q = 92 if "_nor_" in os.path.basename(path) else 88
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.convert("RGB").save(path, quality=q, optimize=True)
    write_import(path)


credits = []


def ph_authors(d: str) -> str:
    info = json.load(open(os.path.join(d, "info.json"), encoding="utf-8"))
    return ", ".join(info["authors"].keys())


def do_tex(src, aid, cat):
    dst = f"{LIB}/textures/{cat}/{aid}"
    if src == "ph":
        d = os.path.join(DL, "ph_tex_" + aid)
        for k in ("diff", "nor_gl", "arm"):
            save_jpg(Image.open(f"{d}/{aid}_{k}_2k.jpg"), f"{dst}/{aid}_{k}_2k.jpg")
        credits.append({"id": aid, "kind": "texture", "cat": cat, "source": "Poly Haven", "author": ph_authors(d),
                        "url": f"https://polyhaven.com/a/{aid}"})
    else:
        d = os.path.join(DL, "acg_" + aid)
        pre = f"{d}/{aid}_2K-JPG_"
        col = Image.open(pre + "Color.jpg").convert("RGB")
        save_jpg(col, f"{dst}/{aid}_diff_2k.jpg")
        save_jpg(Image.open(pre + "NormalGL.jpg"), f"{dst}/{aid}_nor_gl_2k.jpg")
        size = col.size
        rough = Image.open(pre + "Roughness.jpg").convert("L").resize(size)
        ao = Image.open(pre + "AmbientOcclusion.jpg").convert("L").resize(size) if os.path.exists(pre + "AmbientOcclusion.jpg") else Image.new("L", size, 255)
        met = Image.open(pre + "Metalness.jpg").convert("L").resize(size) if os.path.exists(pre + "Metalness.jpg") else Image.new("L", size, 0)
        save_jpg(Image.merge("RGB", (ao, rough, met)), f"{dst}/{aid}_arm_2k.jpg")
        credits.append({"id": aid, "kind": "texture", "cat": cat, "source": "ambientCG", "author": "Lennart Demes (ambientCG)",
                        "url": f"https://ambientcg.com/view?id={aid}"})


def do_mod(aid, cat):
    d = os.path.join(DL, "ph_mod_" + aid)
    dst = f"{LIB}/models/{cat}/{aid}"
    os.makedirs(f"{dst}/textures", exist_ok=True)
    shutil.copy(f"{d}/{aid}.gltf", f"{dst}/{aid}.gltf")
    for b in glob.glob(f"{d}/*.bin"):
        shutil.copy(b, dst)
    for t in glob.glob(f"{d}/textures/*"):
        p = f"{dst}/textures/{os.path.basename(t)}"
        if t.lower().endswith(".jpg"):
            save_jpg(Image.open(t), p)
        else:
            shutil.copy(t, p)
            write_import(p)
    info = json.load(open(os.path.join(d, "info.json"), encoding="utf-8"))
    credits.append({"id": aid, "kind": "model", "cat": cat, "source": "Poly Haven", "author": ", ".join(info["authors"].keys()),
                    "url": f"https://polyhaven.com/a/{aid}", "dims_mm": info.get("dimensions"), "polycount": info.get("polycount"),
                    "name": info.get("name")})


for src, aid, cat, _t in TEX:
    do_tex(src, aid, cat)
    print("tex", aid)
for aid, cat, _r, _t in MOD:
    do_mod(aid, cat)
    print("mod", aid)
json.dump(credits, open(os.path.join(OUT, "credits_assets.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
