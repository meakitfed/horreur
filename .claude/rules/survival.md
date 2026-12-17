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
- `items/` : `ItemDef` + composants (`ItemComponent` : `init_state`, `use`), `ItemStack`, `Inventory`,
  `Pickup` (Interactable routé vers l'hôte), `SurvivalItems` (« Items » : demandes pickup/drop/select/use,
  main diffusée, `HeldItemView`) ; `loot/` : `LootTable`/`LootEntry`, `LootPlacer` (emplacements de la
  feature maison `loot_spots`, déterministe, `taken`) ; `ui/hotbar.gd`.
- `food/survival_food.gd` (« Food ») : prise (clic gauche sur un objet `consumable()`, `eat_seconds`,
  interrompue si la main change) -> `on_consume(ConsumeContext)` ; maladies (`DiseaseDef` à stades,
  `DiseaseCarrier`, vaccin = effet au `vaccine_tag`), pilules (tag `pilule`, mélange). `recipes/` :
  `ItemRecipe` + `RecipeAction` ; `SurvivalRecipes` (« Recipes », invite « Cuire x » via `verb_providers`).
- `shelter/` : `ShelterCriterion` (`passes(maison)`, lit ce que la maison publie) ; `ShelterEvaluator`
  -> `ShelterReport` ; `SurvivalShelter` (« Shelter » : `is_protected` DEHORS/SOUS_TOIT/ABRI, demandes
  barricade/unbarricade) ; `FrontDoor` (visée « Barricader », planches qui bloquent la porte).
- `cycle/` : `DayCycle` (« Cycle » : NUIT/AUBE/JOUR/CRÉPUSCULE, jour, horloge diffusée, démarre à la
  sortie de la camionnette), `SunExposure` (« Sun » : PV selon l'abri, `ebloui`), `SurvivalFatigue`,
  `RunState` (« Run » : mort, défaite, victoire), `Spectator`, `DayLight` (rendu du jour après la météo) ;
  `ui/end_screen.gd`.
- `director/` : `Director` (« Director », hôte : budget par jour, tirage pondéré, pilote le PMSpawner),
  `DirectorContext` (situation), `DirectorEvent` + `EventCondition`/`EventAction` (`conditions/`,
  `actions/`), `DirectorFx` (sons, monstres de base diffusés) ; événements dans `defs/`.
- `weapons/` : `SurvivalWeapons` (« Weapons », hôte : demande `attack`, corps à corps / lancer, cadence,
  usure, `MonsterHit` via `apply_hit` des deux familles, bruit -> `MonsterTargets.noise`), `WeaponThrow`,
  `WeaponController` (clic gauche local, geste de `GripDef.attack_action`, coup au contact), `WeaponFx` ; composant `WeaponComponent`.
- `ui/` (style `HudStyle`, au-dessus de `PerceptionFX` sans fond opaque) : `Hotbar`, `StatusHud` (jauges,
  effets via `SurvivorStats.badges()`), `CycleHud` (jour/heure, abri, aube), `Notifications`
  (`items.message`), `InventoryScreen` (Tab : utiliser, combiner/ranger C, lâcher X), `ItemDetails`.
- `net/survival_sync.gd` : `request(action, args)` -> `on_request` hôte ; `broadcast(kind, args)` ->
  `on_public` ; `on_late_join(callable)` ; profil + vitales -> propriétaire (4 Hz max, au changement).

Guide pas à pas avec exemples à copier : `survival/AJOUTER.md`. Ajouter : effet = `effects/defs/<id>.tres` + 1 ligne `EFFECTS` ; objet = `items/defs/<cat>/<id>.tres` +
1 ligne `ITEMS` (+ ligne dans une table `loot/defs/*.tres`) ; composant = `items/components/<nom>.gd` ;
maladie = `diseases/defs/<id>.tres` (stades inline) + 1 ligne `DISEASES` + `DiseaseChance` dans un
`FoodComponent` ; pilule = `items/defs/pills/<id>.tres` (Food + Consume, effet inline) + 1 ligne `ITEMS` ;
recette = `recipes/defs/<id>.tres` + 1 ligne `RECIPES` (action : `recipes/actions/<nom>.gd`) ;
critère de maison sûre = `shelter/criteria/<nom>.gd` + `shelter/defs/<id>.tres` + 1 ligne `CRITERIA` ;
objet de barricade = un objet avec un `BarricadeComponent` ; arme = `items/defs/weapons/<id>.tres` avec un `WeaponComponent` + 1 ligne `ITEMS` ; événement = `director/defs/<id>.tres`
(conditions/actions inline) + 1 ligne `EVENTS` (condition : `director/conditions/<nom>.gd`, action :
`director/actions/<nom>.gd`) ; stat = constante + `BASE`/`BOUNDS` dans `ids.gd` ; comportement = `extends EffectBehavior` référencé par `behavior`. Nouvelle liste du registre :
la déclarer dans `all_lists()` (test_survival_registry vérifie defs/ et ids).
Réseau : hôte = autorité ; client -> `request`, jamais d'effet direct. Aléatoire de jeu : RNG de l'hôte.
Touches : G réservée (regenerate_world), X lâcher, clic gauche utiliser, 1-8/molette main, Tab inventaire, C combiner. Tests : `test_survival_*`.
