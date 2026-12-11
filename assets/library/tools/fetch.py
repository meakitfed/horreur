"""Télécharge les assets du manifeste dans dl/<nom>/ (un dossier vide par asset).
python fetch.py [dry]"""
import json, os, sys, urllib.request, zipfile, io, concurrent.futures as cf
sys.path.insert(0, os.path.dirname(__file__))
from manifest import TEX, MOD

ROOT = os.path.join(os.path.dirname(__file__), "..", "dl")
UA = {"User-Agent": "asset-fetcher/1.0"}
DRY = len(sys.argv) > 1 and sys.argv[1] == "dry"


def get(url: str) -> bytes:
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def getj(url: str):
    return json.loads(get(url))


def save(path: str, data: bytes):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def ph_tex(aid: str):
    d = os.path.join(ROOT, "ph_tex_" + aid)
    files = getj(f"https://api.polyhaven.com/files/{aid}")
    info = getj(f"https://api.polyhaven.com/info/{aid}")
    want = {"diff": files["Diffuse"]["2k"]["jpg"], "nor_gl": files["nor_gl"]["2k"]["jpg"], "arm": files["arm"]["2k"]["jpg"]}
    size = sum(v["size"] for v in want.values())
    if DRY:
        return aid, size
    for k, v in want.items():
        p = os.path.join(d, f"{aid}_{k}_2k.jpg")
        if not os.path.exists(p):
            save(p, get(v["url"]))
    save(os.path.join(d, "info.json"), json.dumps(info).encode())
    return aid, size


def acg_tex(aid: str):
    d = os.path.join(ROOT, "acg_" + aid)
    if DRY:
        return aid, 0
    if not os.path.exists(os.path.join(d, "done")):
        data = get(f"https://ambientcg.com/get?file={aid}_2K-JPG.zip")
        zipfile.ZipFile(io.BytesIO(data)).extractall(d)
        save(os.path.join(d, "done"), b"")
    return aid, 0


def ph_mod(aid: str, res: str):
    d = os.path.join(ROOT, "ph_mod_" + aid)
    files = getj(f"https://api.polyhaven.com/files/{aid}")
    info = getj(f"https://api.polyhaven.com/info/{aid}")
    g = files["gltf"][res]["gltf"]
    size = g["size"] + sum(v["size"] for v in g["include"].values())
    if DRY:
        return aid, size
    save(os.path.join(d, f"{aid}.gltf"), get(g["url"]))
    for rel, v in g["include"].items():
        p = os.path.join(d, rel)
        if not os.path.exists(p):
            save(p, get(v["url"]))
    save(os.path.join(d, "info.json"), json.dumps(info).encode())
    return aid, size


def main():
    jobs = []
    with cf.ThreadPoolExecutor(8) as ex:
        for src, aid, _c, _t in TEX:
            jobs.append((aid, ex.submit(ph_tex if src == "ph" else acg_tex, aid)))
        for aid, _c, res, _t in MOD:
            jobs.append((aid, ex.submit(ph_mod, aid, res)))
        total = 0
        for name, j in jobs:
            try:
                aid, s = j.result()
                total += s
                print("ok", aid, round(s / 1e6, 1))
            except Exception as e:
                print("ERREUR", name, e)
    print("TOTAL MB", round(total / 1e6))


main()
