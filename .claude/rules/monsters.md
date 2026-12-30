---
paths:
  - "monsters/**"
---
# Monstres

`_base/` : cerveau `Monster` à états, états de base, perception, navigation, audio, attaque, lampe,
`MonsterLocomotion` (à dériver), `MonsterIK`, `MonsterDef` ; doc dans `_base/INTEGRATION.md`.
`<nom>/` : scène, def `.tres`, modèle, animation, sons, `SPEC.md`. Registre : `MonsterRegistry.DEFS`.

Murs : les membres du Grand Maigre butent os par os (`GrandMaigreReach`, `GrandMaigrePose.stop`) ; vérifié par `test_creature_walls`.

Ajouter un monstre :
1. Skill `monster-spec` pour la spec (`monsters/<nom>/SPEC.md`) ; coder seulement après accord.
2. `monsters/<nom>/<nom>.tscn` : racine `Monster` (ou script dérivé qui surcharge `_state_scripts()`)
   + collision ; `Locomotion` (dérivée de `MonsterLocomotion`), `Audio` et autres nœuds seulement s'ils sont à régler.
3. Def `monsters/<nom>/<nom>.tres` (`MonsterDef`) + `preload(...)` dans `MonsterRegistry.DEFS`.
4. Tests dans `tests/test_<nom>.gd` (`test_monster_registry` vérifie déjà l'apparition).

`procedural/` : monstres procéduraux (graine → génome → phénotype + combos → corps → maillage skinné,
animation, voix synthétisée, cerveau), module à part. En partie : `procedural/game/` (`PMSpawner`
« ProcMonsters » sous main : toutes les 30 s à ~40 m d'un joueur (rythme piloté par le `Director`
de la survie : `auto_spawn`, `spawn_interval`, `spawn_near`), graine aléatoire diffusée par l'hôte,
`PMGameWorld` = vrais joueurs/lampes/pas, sol réel, navmesh ; `PMSpawnSync` = réseau).
Plan et points d'extension : `procedural/PLAN.md` ; visionneuse : `procedural/viewer/monster_viewer.tscn`.
Archétypes (la graine choisit d'abord un archétype, gènes tirés dans ses plages) : `procedural/archetypes/<id>.tres`
+ 1 ligne dans `PMArchetypeRegistry.LIST` ; budget de détails `PMDetails` ; réglages dans `procedural/tuning/*.tres`.
Maillage : corps soudé SDF + Surface Nets (`body/pm_sdf_*.gd`, `pm_surface_nets.gd`), repli historique par
`PMMeshTuning.builder` (`tuning/pm_mesh_tuning.tres`) ; ajouter au corps = ajouter des `PMBodySpec.Prim` (`op` = soustraction douce).
Pièces de détail : `procedural/parts/pm_part_<nom>.gd` (`extends PMPart`) + 1 ligne dans `PMPartRegistry.LIST` ;
sculpt du corps soudé : `body/pm_sculpt.gd`, intensités dans `PMArchetype.sculpt` (`tuning/pm_sculpt_tuning.tres`).
Matières de peau : `procedural/materials/<id>.tres` (`PMSkinPreset`) + 1 ligne dans `PMSkinRegistry.LIST`
(shader générique `body/pm_skin.gdshader`, aucune branche par matière) ; yeux réglés par `tuning/pm_eye_tuning.tres`.
Refonte « haute qualité » (archétypes, corps SDF, pièces, matières, locomotion, audio, score) : `docs/monstres/PLAN.md`.
