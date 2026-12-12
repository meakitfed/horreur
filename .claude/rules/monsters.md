---
paths:
  - "monsters/**"
---
# Monstres

`_base/` : cerveau `Monster` à états, états de base, perception, navigation, audio, attaque, lampe,
`MonsterLocomotion` (à dériver), `MonsterIK`, `MonsterDef` ; doc dans `_base/INTEGRATION.md`.
`<nom>/` : scène, def `.tres`, modèle, animation, sons, `SPEC.md`. Registre : `MonsterRegistry.DEFS`.

Ajouter un monstre :
1. Skill `monster-spec` pour la spec (`monsters/<nom>/SPEC.md`) ; coder seulement après accord.
2. `monsters/<nom>/<nom>.tscn` : racine `Monster` (ou script dérivé qui surcharge `_state_scripts()`)
   + collision ; `Locomotion` (dérivée de `MonsterLocomotion`), `Audio` et autres nœuds seulement s'ils sont à régler.
3. Def `monsters/<nom>/<nom>.tres` (`MonsterDef`) + `preload(...)` dans `MonsterRegistry.DEFS`.
4. Tests dans `tests/test_<nom>.gd` (`test_monster_registry` vérifie déjà l'apparition).

`procedural/` : monstres procéduraux (graine → génome → phénotype + combos → corps → maillage skinné,
animation, voix synthétisée, cerveau), module à part, pas encore branché sur la partie.
Plan et points d'extension : `procedural/PLAN.md` ; visionneuse : `procedural/viewer/monster_viewer.tscn`.
