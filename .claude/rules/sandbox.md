---
paths:
  - "sandbox/**"
  - "docs/sandbox/**"
  - "tests/test_sandbox*.gd"
---
# Bac à sable (`sandbox/`)

Lieu fermé, sans génération, pour essayer tout le contenu avec les vrais modules (`docs/sandbox/DESIGN.md`). Menu « Bac à sable », ou jouer `sandbox.tscn`.
- Rempli depuis les registres : ne jamais y écrire un id d'objet, d'effet ou de monstre à la main ; ajouter au registre suffit.
- Nouvelle salle : `rooms/<nom>_room.gd` (extends `SandboxRoom`) + 1 ligne dans `SandboxRooms.LIST`. Fixe dans `build()`, vivant dans `populate()`.
- Module ajouté à `main.gd` : l'ajouter aussi à `Sandbox._assemble()`.
- Réglages : `sandbox_tuning.tres`. `house_seed` doit donner une maison sûre (3/3) de plain-pied sans sous-sol ; `test_sandbox` le vérifie si la génération change.
- Un nœud qui bloque le chemin se pose dans `build()` ; une porte dans `populate()` (hors navmesh).
