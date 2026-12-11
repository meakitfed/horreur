"""Hook Claude Code (PostToolUse sur Write/Edit) : signale un script trop long.

Limite : tools/code_limits.json ("max_lines", et "baseline" : plafond des fichiers déjà au-dessus,
qui ne doivent pas grossir). Code de sortie 2 = message renvoyé à Claude, rien n'est bloqué.
"""
import json
import os
import sys

EXTS = (".gd", ".gdshader", ".gdshaderinc", ".py", ".ps1")


def main() -> int:
    sys.stderr.reconfigure(encoding="utf-8")
    try:
        data = json.load(sys.stdin)
    except Exception:
        return 0
    path = (data.get("tool_input") or {}).get("file_path") or ""
    if not path.endswith(EXTS) or not os.path.isfile(path):
        return 0
    root = os.environ.get("CLAUDE_PROJECT_DIR") or os.getcwd()
    try:
        with open(os.path.join(root, "tools", "code_limits.json"), encoding="utf-8") as f:
            limits = json.load(f)
    except Exception:
        return 0
    rel = os.path.relpath(path, root).replace("\\", "/")
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = len(f.read().split("\n"))
    cap = int(limits.get("baseline", {}).get(rel, limits.get("max_lines", 400)))
    if lines <= cap:
        return 0
    print(
        f"{rel} : {lines} lignes (plafond {cap}). Découpe-le en modules à responsabilité unique "
        f"(voir CLAUDE.md, « Organisation ») avant de continuer.",
        file=sys.stderr,
    )
    return 2


if __name__ == "__main__":
    sys.exit(main())
