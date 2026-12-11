"""Sélectionne ~48 tableaux CC0 (Cleveland Museum of Art Open Access), sombres ou anciens,
les télécharge dans dl/cma_<accession>/ puis les redimensionne (côté long 1024) dans assets/library/paintings/."""
import json, os, re, io, sys, urllib.request, concurrent.futures as cf
from PIL import Image, ImageStat

HERE = os.path.dirname(os.path.abspath(__file__))
DL = os.path.normpath(os.path.join(HERE, "..", "dl"))
OUT = os.path.normpath(os.path.join(HERE, "..", "out"))
LIB = "C:/Users/natha/Documents/Godot/Workspace/horreur/assets/library/paintings"
UA = {"User-Agent": "asset-fetcher/1.0"}

BAN = re.compile(r"nude|naked|bath|venus|leda|susanna|bather|crucif|lucretia|cleopatra", re.I)
KIND = [
    ("still_life", re.compile(r"still life|flowers|fruit|vase|bouquet|game|fish|basket|roses|peonies|grapes|vanitas|skull", re.I)),
    ("portrait", re.compile(r"portrait|self-portrait|mrs\.|mr\.|lady|gentleman|woman|man |girl|boy|child|madame|monsieur|countess|duke|head of|young|old ", re.I)),
    ("landscape", re.compile(r"landscape|view|river|forest|wood|moon|night|sea|coast|storm|lake|valley|mountain|winter|snow|evening|twilight|sunset|ruin|road|mill|farm|harbor|marsh|trees|hills|castle|church|cottage", re.I)),
    ("religious", re.compile(r"saint|st\.|madonna|virgin|christ|holy|angel|annunciation|apostle|prophet|penitent|magdalen", re.I)),
]
QUOTA = {"portrait": 18, "landscape": 15, "still_life": 8, "religious": 3, "genre": 6}


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        return r.read()


def year(s: str) -> int:
    m = re.search(r"(1[3-9]\d\d)", s or "")
    return int(m.group(1)) if m else 9999


arts = []
for line in open(os.path.join(DL, "ph_meta", "cma_raw.txt"), encoding="utf-8"):
    if line.strip():
        arts += json.loads(line)["data"]

cands = []
for a in arts:
    t = a.get("title") or ""
    if a.get("share_license_status") != "CC0" or BAN.search(t):
        continue
    dims = (a.get("dimensions") or {}).get("unframed") or {}
    w, h = dims.get("width"), dims.get("height")
    if not w or not h or not (0.15 <= w <= 2.2 and 0.15 <= h <= 2.2) or not (0.4 < w / h < 2.5):
        continue
    if year(a.get("creation_date")) > 1915:
        continue
    kind = "genre"
    for k, rx in KIND:
        if rx.search(t):
            kind = k
            break
    img = (a.get("images") or {})
    if not img.get("web") or not img.get("print"):
        continue
    cands.append({"acc": a["accession_number"], "title": t, "date": a.get("creation_date"), "kind": kind, "w": w, "h": h,
                  "creator": (a.get("creators") or [{}])[0].get("description", "Anonyme"), "url": a.get("url"),
                  "web": img["web"]["url"], "print": img["print"]["url"]})
print("candidats", len(cands))


def lum(c):
    d = os.path.join(DL, "cma_web")
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, c["acc"] + ".jpg")
    if not os.path.exists(p):
        open(p, "wb").write(get(c["web"]))
    c["lum"] = ImageStat.Stat(Image.open(p).convert("L")).mean[0]
    return c


with cf.ThreadPoolExecutor(8) as ex:
    cands = list(ex.map(lum, cands))

sel = []
for kind, n in QUOTA.items():
    pool = sorted([c for c in cands if c["kind"] == kind], key=lambda c: c["lum"])
    sel += pool[:n]
print("sélection", len(sel), {k: sum(1 for c in sel if c["kind"] == k) for k in QUOTA})


def fetch(c):
    d = os.path.join(DL, "cma_" + c["acc"])
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, "print.jpg")
    if not os.path.exists(p):
        open(p, "wb").write(get(c["print"]))
    im = Image.open(p).convert("RGB")
    s = 1024 / max(im.size)
    im = im.resize((round(im.size[0] * s), round(im.size[1] * s)), Image.LANCZOS)
    os.makedirs(LIB, exist_ok=True)
    c["id"] = "cma_" + re.sub(r"[^0-9a-z]+", "_", c["acc"].lower()).strip("_")
    c["file"] = c["id"] + ".jpg"
    c["px"] = im.size
    im.save(os.path.join(LIB, c["file"]), quality=90, optimize=True)
    return c


with cf.ThreadPoolExecutor(6) as ex:
    sel = list(ex.map(fetch, sel))
json.dump(sel, open(os.path.join(OUT, "paintings.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
for c in sel:
    print(c["kind"], round(c["lum"]), c["date"], c["title"][:50], c["w"], c["h"])
