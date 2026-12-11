# ATTENTION : régénère catalog_source.json et écrase les retouches faites à la main (ex. brass_candleholders_03 place:floor,
# vintage_grandfather_clock_01 scale 1.0). Pour un ajout ponctuel, éditer plutôt catalog_source.json.
"""Écrit assets/library/catalog_source.json (source éditable du catalogue) et CREDITS.md."""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(__file__))
from manifest import TEX, MOD
from wallpapers import DESIGNS

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "out"))
LIB = "C:/Users/natha/Documents/Godot/Workspace/horreur/assets/library"
DL = os.path.normpath(os.path.join(HERE, "..", "dl"))
credits = {c["id"]: c for c in json.load(open(os.path.join(OUT, "credits_assets.json"), encoding="utf-8"))}
paintings = json.load(open(os.path.join(OUT, "paintings.json"), encoding="utf-8"))

ph_tex = json.load(open(os.path.join(DL, "ph_meta", "textures.json"), encoding="utf-8"))
ACG_SIZE = {"Tiles133C": 1.0, "Fabric001": 0.5, "Fabric028": 1.0, "Fabric029": 1.0, "Carpet015": 1.0, "Carpet008": 1.0,
            "Carpet012": 1.0, "Carpet004": 1.0, "Plaster007": 2.0, "PaintedPlaster012": 2.0}


# Modèles fournis en lot (plusieurs objets côte à côte) : une entrée par objet, filtrée par préfixes
# des nœuds de premier niveau de la scène.
SPLITS = {
    "wine_bottles_01": [(k, ["wine_bottles_01_" + k]) for k in ("bordeaux", "alsace", "burgundy", "champagne")],
    "brass_candleholders": [(f"0{i}", [f"brass_candleholder_0{i}"]) for i in (1, 2, 3)],
    "brass_goblets": [(f"0{i}", [f"brass_goblet_0{i}"]) for i in (1, 2, 3)],
    "vintage_suitcase": [(f"0{i}", [f"vintage_suitcase_0{i}"]) for i in (1, 2)],
    "throw_pillows_01": [(f"0{i}", [f"throw_pillows_01_pillow0{i}"]) for i in (1, 2)],
    "vintage_crutches_01": [(f"0{i}", [f"vintage_crutches_01_crutch0{i}"]) for i in (1, 2)],
    "office_notepads": [("yellow_pad", ["office_notepads_yellow_pad"]), ("note_stack", ["office_notepads_note_stack"]),
                        ("sticky_stack", ["office_notepads_sticky_stack"]), ("a4_stack", ["office_notepads_a4_stack"])],
    "tea_set_01": [("teapot", ["tea_set_01_teapot_01"]), ("sugar_cup", ["tea_set_01_sugar_cup_01"]),
                   ("cup_01", ["tea_set_01_cup_small_01"]), ("cup_02", ["tea_set_01_cup_small_02"]),
                   ("saucer_03", ["tea_set_01_saucer_circular_03"]), ("plate_square", ["tea_set_01_plate_large_square_01"]),
                   ("plate_round", ["tea_set_01_plate_large_circular_03"])],
}

entries = []


def tags(s):
    return s.split()


for src, aid, cat, t in TEX:
    if src == "ph":
        dm = ph_tex[aid].get("dimensions") or [2000, 2000]
        size = [round(dm[0] / 1000, 3), round(dm[1] / 1000, 3)]
    else:
        s = ACG_SIZE.get(aid, 1.0 if not aid.startswith("Wallpaper") else 0.6)
        size = [s, s]
    entries.append({"id": aid.lower(), "kind": "material", "category": cat, "path": f"res://assets/library/textures/{cat}/{aid}/{aid}.tres",
                    "tags": tags(t), "real_size": size})

for wid, _m, _b, _c1, _c2, state, t in DESIGNS:
    entries.append({"id": wid, "kind": "material", "category": "wallpaper", "path": f"res://assets/library/textures/wallpaper/{wid}/{wid}.tres",
                    "tags": ["use:wall"] + tags(t) + [f"state:{state}"], "real_size": [0.53, 0.53]})
entries.append({"id": "lath_exposed", "kind": "material", "category": "damage", "path": "res://assets/library/textures/damage/lath_exposed/lath_exposed.tres",
                "tags": tags("use:wall use:ceiling room:any style:modest state:ruined tone:mid damage:lath"), "real_size": [0.5, 0.5]})
entries.append({"id": "lath_plaster_broken", "kind": "material", "category": "damage", "path": "res://assets/library/textures/damage/lath_plaster_broken/lath_plaster_broken.tres",
                "tags": tags("use:wall use:ceiling room:any style:modest state:ruined tone:light damage:lath damage:plaster"), "real_size": [0.5, 0.5]})

for aid, cat, res, t in MOD:
    c = credits[aid]
    dm = c.get("dims_mm")
    e = {"id": aid.lower(), "kind": "model", "category": cat, "path": f"res://assets/library/models/{cat}/{aid}/{aid}.gltf", "tags": tags(t)}
    if dm:
        e["reference_size"] = [round(x / 1000, 3) for x in dm]  # dimensions annoncées par la source (x, y, z ?)
    if aid in SPLITS:
        for suffix, parts in SPLITS[aid]:
            v = dict(e)
            v["id"] = (aid + "_" + suffix).lower()
            v["parts"] = parts
            v.pop("reference_size", None)  # la référence vaut pour l'ensemble, pas pour une pièce
            entries.append(v)
    else:
        entries.append(e)


def era(date):
    m = re.search(r"(1[3-9]\d\d)", date or "")
    y = int(m.group(1)) if m else 1700
    return "old" if y < 1800 else ("19c" if y < 1900 else "early20c")


FIX = {"Boy Fishing": "genre", "Tompkins Matteson": "portrait", "Mary Fairlie Cooper": "portrait"}
for p in paintings:
    kind = FIX.get(p["title"].strip(), p["kind"])
    pw, ph = p["px"]
    if (pw > ph) != (p["w"] > p["h"]) and abs(pw / ph - 1) > 0.1:
        p["w"], p["h"] = p["h"], p["w"]  # dimensions du musée inversées par rapport à l'image
    fmt = "portrait" if p["h"] > p["w"] * 1.08 else ("landscape" if p["w"] > p["h"] * 1.08 else "square")
    rooms = {"portrait": "room:living room:hall room:study room:dining", "landscape": "room:living room:dining room:bedroom room:hall",
             "still_life": "room:dining room:kitchen room:living", "religious": "room:bedroom room:hall", "genre": "room:living room:study room:hall"}[kind]
    entries.append({"id": p["id"], "kind": "image", "category": "painting", "path": f"res://assets/library/paintings/{p['file']}",
                    "tags": [f"art:{kind}", f"format:{fmt}", f"era:{era(p['date'])}", "style:bourgeois", "state:worn",
                             "tone:dark" if p["lum"] < 50 else "tone:mid", "place:wall"] + rooms.split(),
                    "real_size": [round(p["w"], 3), round(p["h"], 3)],
                    "title": p["title"].strip(), "credit": f"{p['creator']}, {p['date']}", "source_url": p["url"]})

entries.sort(key=lambda e: e["id"])
lines = ",\n".join("  " + json.dumps(e, ensure_ascii=False) for e in entries)
doc = "Source du catalogue : une entrée par ligne. Après modification, relancer : godot --headless --path . -s res://core/catalog/build_catalog.gd"
open(f"{LIB}/catalog_source.json", "w", encoding="utf-8", newline="\n").write('{\n "_doc": ' + json.dumps(doc, ensure_ascii=False) + ',\n "entries": [\n' + lines + "\n ]\n}\n")
print(len(entries), "entrées")

# --- CREDITS.md
L = ["# Crédits de la bibliothèque d'assets (`assets/library/`)", "",
     "Tous les assets sont sous licence **CC0 1.0** (domaine public) : aucune attribution n'est exigée, elle est donnée par courtoisie.", "",
     "## Textures PBR (2k)", "", "| Id | Catégorie | Source | Auteur(s) | URL |", "|---|---|---|---|---|"]
for src, aid, cat, _t in TEX:
    c = credits[aid]
    L.append(f"| `{aid}` | {cat} | {c['source']} | {c['author']} | {c['url']} |")
L += ["", "Textures ambientCG : ORM recomposé (AO, Roughness, Metalness) pour ce projet. Textures Poly Haven : JPEG recompressés (qualité 88 à 92).", "",
      "### Textures générées pour ce projet (CC0)", "",
      "| Id | Origine |", "|---|---|"]
for wid, motif, *_ in DESIGNS:
    L.append(f"| `{wid}` | Papier peint procédural (motif {motif}, vieillissement), script `wallpapers.py`, CC0 |")
L.append("| `lath_exposed`, `lath_plaster_broken` | Dérivés de `raw_wooden_floor_01` et `white_stucco` (Poly Haven, CC0) : lattes, clés de plâtre, plâtre arraché |")
L += ["", "## Modèles glTF (Poly Haven)", "", "| Id | Catégorie | Auteur(s) | Triangles (source) | URL |", "|---|---|---|---|---|"]
for aid, cat, res, _t in MOD:
    c = credits[aid]
    L.append(f"| `{aid}` ({res}) | {cat} | {c['author']} | {c.get('polycount')} | {c['url']} |")
L += ["", "## Tableaux (Cleveland Museum of Art, Open Access, CC0)", "",
      "Images redimensionnées (côté long 1024 px), proportions de la toile conservées.", "",
      "| Id | Œuvre | Artiste, date | URL |", "|---|---|---|---|"]
for p in paintings:
    L.append(f"| `{p['id']}` | {p['title'].strip()} | {p['creator']}, {p['date']} | {p['url']} |")
open(f"{LIB}/CREDITS.md", "w", encoding="utf-8", newline="\n").write("\n".join(L) + "\n")
