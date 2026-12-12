---
paths:
  - "survival/**"
---
# Survie (`survival/`)

Plan et contrats : `docs/survie/PLAN.md`. Module autonome ; ancrages : `main.gd` (`SurvivalGame`,
`send_all_to`), `player.gd` (`move_mul`, `sprint_mul`, `can_sprint`).
- `survival_game.gd` (« Survival » sous main) assemble tout ; `survival_registry.gd` (listes de preload,
  `all_lists()`) ; `survival_tuning.gd` + `data/tuning.tres` : TOUTE valeur de jeu (aucune en dur).
- `ids.gd` (`Stat`) : ids, base, bornes des stats ; `Stat.PROFILE` = ce qui part au propriétaire.
- `effects/` : `StatModifier` (ADD/MUL/MAX), `StatusEffect` (REFRESH/ADD/INDEPENDENT, rampes, tags,
  `behavior`), `EffectBehavior` ; `defs/*.tres`. `stats/` : `EffectStack` (pure logique), `EffectInstance`,
  `SurvivorStats` (sous `Players/<id>`, hôte autoritaire, endurance déduite de la vitesse).
- `perception/` : `PerceptionProfile` (résolu par l'hôte) -> `PerceptionFX` (shader plein écran, masqué
  à 0), `AudioFX` (passe-bas + volume sur Master, sifflement), `BodyFX` (joueur local).
- `net/survival_sync.gd` : `request(action, args)` -> `on_request` hôte ; `broadcast(kind, args)` ->
  `on_public` ; `on_late_join(callable)` ; profil + vitales -> propriétaire (4 Hz max, au changement).

Ajouter : effet = `effects/defs/<id>.tres` + 1 ligne `EFFECTS` ; stat = constante + `BASE`/`BOUNDS` dans
`ids.gd` ; comportement = `extends EffectBehavior` référencé par `behavior`. Nouvelle liste du registre :
la déclarer dans `all_lists()` (test_survival_registry vérifie defs/ et ids).
Réseau : hôte = autorité ; client -> `request`, jamais d'effet direct. Aléatoire de jeu : RNG de l'hôte.
Touche G réservée (regenerate_world). Tests : `test_survival_*`.
