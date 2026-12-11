"""Réécrit tools/code_limits.json : baseline = scripts .gd au-delà de max_lines, à leur taille actuelle.

À lancer seulement après avoir DÉCOUPÉ un fichier (pour abaisser ou retirer son plafond),
jamais pour autoriser un fichier à grossir.
    python tools/update_code_limits.py
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SKIP = {"addons", ".godot", "build", ".git"}
PATH = os.path.join(ROOT, "tools", "code_limits.json")

with open(PATH, encoding="utf-8") as f:
    limits = json.load(f)
max_lines = int(limits.get("max_lines", 400))
old = limits.get("baseline", {})
baseline = {}
for dirpath, dirs, files in os.walk(ROOT):
    dirs[:] = [d for d in dirs if d not in SKIP and not d.startswith(".")]
    for name in files:
        if not name.endswith(".gd"):
            continue
        full = os.path.join(dirpath, name)
        rel = os.path.relpath(full, ROOT).replace("\\", "/")
        with open(full, encoding="utf-8", errors="replace") as f:
            n = len(f.read().split("\n"))
        if n > max_lines:
            # Un plafond ne remonte jamais.
            baseline[rel] = min(n, int(old.get(rel, n)))
limits["baseline"] = dict(sorted(baseline.items()))
with open(PATH, "w", encoding="utf-8", newline="\n") as f:
    json.dump(limits, f, ensure_ascii=False, indent=1)
    f.write("\n")
print(f"{len(baseline)} fichier(s) au-delà de {max_lines} lignes")
