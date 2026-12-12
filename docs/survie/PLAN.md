# Survie : méta-plan

Plan de mise en œuvre de la boucle de survie (jours, abri, vivres, états, objets, événements).
Chaque phase = un agent, une session. Les prompts des agents sont en fin de chaque phase.

## 1. Vision

1. Survivre X jours en coop (1 à 4 joueurs), monde de la graine existante.
2. Le jour, le soleil tue dehors : on le passe dans une maison **validée** (critères de sécurité) dont la
   porte d'entrée porte un « truc » (barricade).
3. La nuit, on sort chercher des vivres ; les maisons proches se vident, il faut aller de plus en plus loin.
4. Le butin est placé de façon déterministe par la graine ; ce qui a été pris est un état de partie (hôte).
5. Un directeur d'événements empile, jour après jour, monstres, intempéries, etc., selon la situation
   (ex. : un joueur isolé du groupe dans une maison attire un monstre précis).
6. Chaque joueur a des statistiques (santé, satiété, fatigue, endurance) et des effets/statuts empilables.
7. Les effets agissent sur la vue (flou, ondulation, vision double, tunnel, teinte), l'ouïe (étouffement,
   acouphène) et le corps (vitesse, course, endurance).
8. Chaque aliment porte ses maladies potentielles ; un réchaud les retire (cuisson) ; des vaccins immunisent.
9. Des pilules de couleur nourrissent énormément et donnent des + et des − (vue troublante, comme ivre).
10. Tout est **data-driven** : ajouter un objet, effet, maladie, interaction, événement ou critère = un fichier
    + une ligne de registre ; règles et valeurs de réglage dans `survival/data/tuning.tres`.

### Questions ouvertes (valeur par défaut prise en attendant, toutes dans `SurvivalTuning`)

| Question | Défaut (champ de `tuning.tres`) |
|---|---|
| Combien de jours X ? | 7 (`days_to_survive`) ; victoire à la fin du jour X |
| Durée nuit / jour ? | nuit 10 min, jour 3 min réelles (`night_seconds`, `day_seconds`) ; aube/crépuscule 30 s d'alerte |
| Que fait le soleil exactement ? | hors abri validé : 5 PV/s + éblouissement ; sous un toit non validé : 1 PV/s (`sun_dps_outside`, `sun_dps_roofed`) |
| Nature du « truc sur la porte » ? | objet générique à composant `Barricade` (ex. « Planches et clous »), posé par [E] en 5 s (`barricade_seconds`) |
| Critères de sécurité ? | porte d'entrée présente et fermée, toit sans trou, pas d'ouverture béante au RDC (liste de `.tres`) |
| Que se passe-t-il à la mort ? | spectateur (suit un coéquipier) jusqu'à la fin ; défaite si tous morts (`revive_enabled = false`) |
| Faim ? | satiété 100 → 0 en ~2 nuits ; à 0 : −0,2 PV/s et fatigue ×2 (`hunger_per_min`, `starving_dps`) |
| Fatigue : comment récupérer ? | monte en courant et la nuit ; baisse au repos (immobile/accroupi) dans l'abri le jour (`rest_per_min`) |
| Les maladies se transmettent entre joueurs ? | non (`contagion_enabled = false`) |
| Le joueur voit-il les maladies d'un aliment ? | non ; il voit seulement « cru / cuit » (`show_food_diseases = false`) |
| Pilules : couleur → effets fixe ou mélangée par partie ? | fixe (`shuffle_pill_colors = false` ; si vrai, mélange par la graine) |
| Monstres tuables par les armes ? | non : étourdis / repoussés (`monsters_killable = false`) |
| Taille d'inventaire ? | 8 emplacements, piles, pas de poids (`inventory_slots`) |
| Le butin réapparaît-il ? | non (`loot_respawn = false`) |
| Événements le jour, dans l'abri ? | seulement les événements marqués `allow_day` |
| Lâcher / donner un objet ? | oui, lâcher au sol (X ; G est pris par `regenerate_world`), ramassable par tous (`drop_enabled`) |
| Solo ? | mêmes règles, l'hôte est local |

## 2. Architecture d'extensibilité

Nouveau module autonome `survival/` (ne touche les autres modules que par leurs API publiques).
Seuls points d'ancrage : 1 nœud `SurvivalGame` ajouté par `main.gd`, 3 champs de modulation dans
`player.gd`, une feature de maison qui **publie des emplacements** (sans rien savoir des objets),
1 méthode publique d'apparition dans `PMSpawner`, 1 point d'impact sur `Monster`.

```
survival/
  survival_game.gd        # SurvivalGame : assemble tout, seul contact avec main.gd
  survival_registry.gd    # SurvivalRegistry : ITEMS, EFFECTS, DISEASES, RECIPES, EVENTS, CRITERIA, LOOT
  survival_tuning.gd      # SurvivalTuning (Resource) ; data/tuning.tres
  ids.gd                  # Stat : StringName des stats (&"health", &"vision_blur"...)
  stats/      survivor_stats.gd (nœud sous Players/<id>), effect_stack.gd, effect_instance.gd
  effects/    status_effect.gd, stat_modifier.gd, effect_behavior.gd ; defs/*.tres
  perception/ perception_profile.gd, perception_fx.gd, perception.gdshader, audio_fx.gd, body_fx.gd
  items/      item_def.gd, item_component.gd, components/*.gd, item_stack.gd, inventory.gd,
              pickup.gd, survival_items.gd, held_item_view.gd ;
              defs/<food|meds|pills|tools|weapons|barricade>/*.tres
  loot/       loot_table.gd, loot_entry.gd, loot_placer.gd ; defs/*.tres (tables)
  diseases/   disease_def.gd, disease_stage.gd ; defs/*.tres
  recipes/    item_recipe.gd, recipe_action.gd, actions/*.gd ; defs/*.tres
  shelter/    shelter_criterion.gd, criteria/*.gd, shelter_evaluator.gd, front_door.gd
  cycle/      day_cycle.gd, sun_exposure.gd, run_state.gd
  director/   director.gd, director_event.gd, event_condition.gd, conditions/*.gd,
              event_action.gd, actions/*.gd ; events/*.tres
  weapons/    weapon_controller.gd, hit.gd
  net/        survival_sync.gd
  ui/         hud, inventaire, état
```

**Registre** : `SurvivalRegistry` = listes de `preload("…tres")` (convention du dépôt « 1 fichier + 1
ligne », sûr à l'export). Le test `test_survival_registry` parcourt les dossiers `defs/` et échoue si un
`.tres` n'est pas enregistré ou si un id est dupliqué : on ne peut pas l'oublier.
Ids = `StringName` uniques ; tout se référence par id (réseau compact, `.tres` lisibles).

**Briques** (toutes `Resource`, éditables dans l'inspecteur) :
- `StatModifier` : `stat`, `op` (ADD / MUL / MAX), `value`. Stats de perception normalisées 0..1 :
  `vision_blur`, `vision_wobble`, `vision_double`, `vision_tunnel`, `vision_tint` (+ `tint_color`),
  `vision_dark`, `hearing_muffle`, `hearing_ring` ; corps : `move_mul`, `sprint_mul`, `can_sprint`,
  `stamina_max`, `stamina_regen` ; métabolisme : `hunger_rate`, `fatigue_rate`, `health_regen`.
- `StatusEffect` : `id`, `name`, `duration` (0 = jusqu'au retrait), `stack_mode` (REFRESH / ADD /
  INDEPENDENT), `max_stacks`, `modifiers: Array[StatModifier]` (multipliés par le nombre de piles),
  `ramp_in/ramp_out` (s), `tags`, `tint_color`, `behavior: Script` optionnel (`EffectBehavior` :
  `on_apply / tick(stats, instance, dt) / on_remove`, hôte seulement).
- Empilement : `EffectStack.resolve()` = base + Σ ADD, × Π MUL, puis au moins chaque MAX, puis bornes
  (`Stat.BOUNDS`) → `PerceptionProfile`. Piles : ADD × piles, MUL ^ piles, MAX inchangé ; × poids de rampe.
- `ItemDef` : `id`, `name`, `description`, `icon`, `world_scene`, `max_stack`, `tags`,
  `components: Array[ItemComponent]`. Composants (composition, pas d'héritage) :
  `Food` (nutrition, `diseases: Array[DiseaseChance]`, `raw`), `Consume` (effets appliqués, retirés),
  `Vaccine` (maladies, durée d'immunité), `Cure`, `HeatSource`, `Barricade` (secondes de pose, solidité),
  `Weapon` (dégâts, portée, cadence, bruit, usure). Un objet = n'importe quelle combinaison.
- `ItemStack` : `id`, `count`, `state: Dictionary` (ex. `{cooked: true, diseases: [&"salmonelle"]}`) ;
  les maladies d'un aliment sont tirées **à sa création** (graine pour le butin).
- `DiseaseDef` : `id`, `incubation`, `stages: Array[DiseaseStage]` (durée + effets), `cured_by_tags`,
  `removed_by_cooking: bool`, `vaccine_tag`.
- `ItemRecipe` (interaction objet↔objet) : `tool_tag` (ex. `heat_source`), `target_tag` (ex. `raw_food`),
  `seconds`, `prompt` (« Cuire »), `actions: Array[RecipeAction]` (scripts : `SetState`, `RemoveDiseases`,
  `Transform(id)`, `ConsumeTool(n)`). L'invite `[E] Cuire <objet>` apparaît quand on vise un outil posé
  avec un objet compatible en main (réutilise `Interactable`, `prompt` dynamique).
- `DirectorEvent` : `id`, `weight`, `weight_per_day`, `min_day`, `cooldown`, `max_per_night`, `cost`
  (budget d'intensité qui croît par jour), `allow_day`, `target` (GROUP / PLAYER),
  `conditions: Array[EventCondition]`, `actions: Array[EventAction]`.
  Conditions (scripts paramétrés) : `PlayerIsolated(distance, in_house)`, `IsNight`, `DayAtLeast`,
  `WeatherIs`, `PlayerHasEffect(tag)`, `PlayerSprinting`… Actions : `SpawnProcMonster(distance, seed_filter)`,
  `SpawnMonsterDef(def)`, `SetWeather(preset, durée)`, `PlaySound3D`, `ApplyEffect(effect)`.
- `ShelterCriterion` : script `evaluate(house_info) -> {ok, reason}` + `.tres` de paramètres.

### Gabarits (exacts à la forme près)

**Objet** : `survival/items/defs/food/pomme.tres` + 1 ligne dans `SurvivalRegistry.ITEMS`.
```
[gd_resource type="Resource" script_class="ItemDef" format=3]
[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1"]
[ext_resource type="Script" path="res://survival/items/components/food.gd" id="2"]
[ext_resource type="Resource" path="res://survival/diseases/defs/vers.tres" id="3"]
[sub_resource type="Resource" id="f"]
script = ExtResource("2")
nutrition = 15.0
diseases = [{ "disease": ExtResource("3"), "chance": 0.2 }]
[resource]
script = ExtResource("1")
id = &"pomme"
name = "Pomme"
max_stack = 5
tags = [&"food", &"raw_food"]
components = [SubResource("f")]
```
**Effet** : `effects/defs/ivresse.tres` : `id = &"ivresse"`, `duration = 90`, `stack_mode = ADD`,
`max_stacks = 3`, `modifiers = [vision_wobble +0.3, vision_double +0.2, move_mul ×0.9]` + 1 ligne `EFFECTS`.
**Maladie** : `diseases/defs/salmonelle.tres` : `incubation = 120`, `stages = [{60 s, [nausée]},
{240 s, [fièvre, vision_blur +0.3, stamina_max ×0.6]}]`, `removed_by_cooking = true`,
`vaccine_tag = &"vaccin_digestif"` + 1 ligne `DISEASES`.
**Interaction** : `recipes/defs/cuire.tres` : `tool_tag = &"heat_source"`, `target_tag = &"raw_food"`,
`seconds = 8`, `prompt = "Cuire"`, `actions = [SetState(cooked=true), RemoveDiseases(cooking)]` + 1 ligne
`RECIPES`. Nouvelle action : `recipes/actions/<nom>.gd` (`extends RecipeAction`, `apply(stack, ctx)`).
**Événement** : `director/events/rodeur_isole.tres` : `weight = 1`, `weight_per_day = 0.5`, `min_day = 2`,
`cooldown = 180`, `target = PLAYER`, `conditions = [PlayerIsolated(30 m, in_house = true), IsNight]`,
`actions = [SpawnProcMonster(distance = 15, seed_filter = &"rodeur")]` + 1 ligne `EVENTS`.
Nouvelle condition : `director/conditions/<nom>.gd` (`extends EventCondition`, `test(ctx, target) -> bool`).
**Critère de maison sûre** : `shelter/criteria/<nom>.gd` (`extends ShelterCriterion`) + `.tres` + 1 ligne `CRITERIA`.

## 3. Règles réseau

- **Hôte = autorité** : inventaires, stats et effets de chaque joueur, butin pris, barricades, horloge
  jour/nuit, directeur, maladies, dégâts. Les clients envoient des **demandes** (`SurvivalSync._rpc_request(
  action, args)` : ramasser, utiliser, combiner, lâcher, barricader, frapper) ; l'hôte valide et diffuse.
- Hôte → propriétaire : son inventaire et son `PerceptionProfile` (au changement + 4 Hz max).
  Hôte → tous : état public (objet en main, objets pris/lâchés, barricades, horloge, morts, fin de partie).
- Arrivée tardive / monde prêt : `send_all_to(peer)` comme `PMSpawner` (`NetPeers.world_ready`).
- Le joueur reste piloté par sa machine (`_rpc_state`) : il applique localement `move_mul`, `can_sprint`
  reçus de l'hôte ; le rendu vue/ouïe est purement local.
- Ramassage : l'`Interactable` du butin passe par `net_route_interact` → demande à l'hôte (premier arrivé
  servi), jamais d'effet direct rejoué chez tous.
- **Déterministe (graine)** : emplacements de butin (feature de maison), objets et quantités par
  emplacement, maladies portées par ces aliments, mélange des couleurs de pilules si activé
  (`ctx.seed_for("loot", house_id, spot)`). Id stable d'un butin = `house_id:spot`.
- **Aléatoire de jeu (RNG de l'hôte, `randomize()`)** : contamination à l'ingestion, tirages du directeur,
  monstres (comme `PMSpawner`), météo choisie, dégâts. Jamais `randf()` global hors de ces RNG d'hôte.

## 4. Phases

| # | Phase | Dépend de |
|---|---|---|
| 1 | Socle : registre, réglages, stats, effets empilables, rendu des effets, synchro | — |
| 2 | Objets, inventaire, ramassage, lâcher, butin placé dans les maisons, barre rapide minimale | 1 |
| 3 | Nourriture, faim, maladies, réchaud (recettes), vaccins, pilules | 2 |
| 4 | Maison sûre : critères, porte d'entrée, barricade | 2 |
| 5 | Jour/nuit, soleil, santé/mort, compteur de jours, victoire/défaite, fatigue/repos | 1, 4 |
| 6 | Directeur d'événements : escalade, situations, intempéries, monstres | 5 |
| 7 | Armes | 2, 6 |
| 8 | HUD/UI : inventaire, état, jour/heure, abri ; guide `survival/AJOUTER.md` (livrée) | 1–7 |

Ordre ajusté : la maison sûre passe avant le cycle jour/nuit, car le soleil se calcule à partir de l'abri.

Contraintes communes à tous les prompts (désignées « CONTRAINTES » ci-dessous) :
> Lis `CLAUDE.md`, `.claude/rules/*.md` utiles et `docs/survie/PLAN.md` (sections 2 et 3). GDScript typé
> strict, commentaires en français, < 400 lignes par fichier (sinon découper), 1 fichier + 1 ligne de
> registre. Lecture par plages, pas de grep large. NE LANCE PAS le jeu ; tests headless seulement
> (`godot --headless --path . --import` puis `godot --headless --path . --fixed-fps 120 -s
> res://tests/run_all.gd -- <filtre>`, puis la suite complète avant commit). D'autres modifications non
> commitées existent : `git add` uniquement de tes fichiers. Commit en français, terminé par :
> `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` puis
> `Claude-Session: https://claude.ai/code/session_01NxS5hhNzvo3rM23KeyXQ6d` ; `git pull --rebase
> --autostash` puis `git push` sur `main`. Rapport final ≤ 10 lignes : fichiers, API, tests, écarts au plan.

### Phase 1 — Socle
Créer `survival/` (registre, `SurvivalTuning` + `data/tuning.tres` avec tous les défauts de la section 1),
`ids.gd`, `StatModifier`, `StatusEffect`, `EffectBehavior`, `EffectStack`, `SurvivorStats` (santé,
satiété, fatigue, endurance ; consommation d'endurance en course), `PerceptionProfile`,
`PerceptionFX` (CanvasLayer + shader plein écran : flou, ondulation, double, tunnel, teinte, assombrissement),
`AudioFX` (passe-bas + volume + sifflement sur le Master), `BodyFX` (applique `move_mul`, `sprint_mul`,
`can_sprint` au joueur local), `SurvivalSync` (squelette demandes/diffusions), `SurvivalGame` ajouté par `main.gd`.
Exemples : 3 effets (`ivresse`, `epuisement`, `acouphene`). Règle `.claude/rules/survival.md` (≤ 25 lignes).
Tests : `test_survival_registry` (tout `.tres` de `defs/` enregistré, ids uniques), `test_survival_effects`
(empilement ADD/MUL/MAX, piles max, expiration, rampes, profil borné), `test_survival_perception`
(shader compilé, paramètres appliqués, vitesse joueur modulée).
Fin : un effet appliqué par code chez l'hôte modifie la vue/l'ouïe/la vitesse du bon joueur.

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur (horreur coop 4 joueurs, Steam P2P,
monde par graine). Tu réalises la PHASE 1 (socle survie) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Objectifs :
- Crée survival/ selon l'arborescence de la section 2 (seulement ce qui sert à la phase 1).
- SurvivalRegistry (listes de preload), SurvivalTuning + survival/data/tuning.tres avec TOUS les défauts
  du tableau des questions ouvertes (aucune valeur en dur ailleurs).
- StatModifier, StatusEffect, EffectBehavior, EffectStack (résolution base + ΣADD × ΠMUL, MAX, bornes),
  SurvivorStats (nœud ajouté sous chaque Players/<id> ; santé, satiété, fatigue, endurance).
- PerceptionProfile ; PerceptionFX (shader plein écran : flou, ondulation, vision double, tunnel, teinte,
  assombrissement, intensité 0 = aucun coût) ; AudioFX (passe-bas/volume/sifflement sur Master) ;
  BodyFX : ajoute à player/player.gd le minimum (move_mul, sprint_mul, can_sprint lus dans
  _physics_process) — vérifie tools/code_limits.json.
- SurvivalSync : hôte autoritaire, profil envoyé au propriétaire (au changement, 4 Hz max), squelette
  _rpc_request(action, args). SurvivalGame instancié par main.gd (une ou deux lignes).
- Exemples : effets ivresse, epuisement, acouphene (.tres).
- .claude/rules/survival.md (paths: survival/**) : carte du module et recettes d'ajout, ≤ 25 lignes.
Tests : test_survival_registry, test_survival_effects, test_survival_perception (voir plan).
Commit « Survie : socle (registre, stats, effets empilables, rendu) ».
```

### API livrée par la phase 1 (contrat pour les phases suivantes)
- `SurvivalGame` (nœud « Survival » sous main) : `tuning`, `sync`, `stats_of(player)`, `stats_of_peer(id)`,
  `local_stats()`, `all_stats()`, `apply_effect(peer, id, n)` (hôte), `send_all_to(peer)`. Les systèmes
  des phases suivantes s'y ajoutent comme enfants (jamais dans `main.gd`).
- `SurvivorStats` (« SurvivorStats » sous `Players/<id>`, `SurvivorStats.of(player)`) : `health`, `satiety`,
  `fatigue`, `stamina`, `effects: EffectStack`, `profile`, `apply_effect(id|def, n)`, `remove_effect(id,
  immediate)`, `remove_effects_tagged(tag)`, `stat(id)`, `add_health/add_satiety/add_fatigue(delta)`,
  `is_sprinting()`, `is_exhausted()` ; signaux `profile_changed`, `vitals_changed`. Faim et fatigue ne
  s'écoulent pas encore (phases 3 et 5 : à faire dans `_physics_process` via `Stat.HUNGER_RATE`…).
- `SurvivalSync` : `request(action, args)` (client → hôte, direct chez l'hôte) / `on_request(action,
  func(peer, args))` ; `broadcast(kind, args)` (hôte → tous + soi) / `on_public(kind, func(args))` ;
  `send_public_to(peer, kind, args)` ; `on_late_join(func(peer))` pour l'état complet d'une arrivée.
- `SurvivalRegistry` : `tuning()`, `EFFECTS`, `effect(id)`, `all_lists()` (y déclarer chaque nouvelle liste).
- `player.gd` : `move_mul`, `sprint_mul`, `can_sprint` (écrits par `BodyFX` pour le joueur local).

### Phase 2 — Objets, inventaire, butin
`ItemDef`, `ItemComponent`, `ItemStack`, `Inventory` (hôte, `inventory_slots`), `Pickup` (corps +
`Interactable` « Ramasser <nom> », routé vers l'hôte), lâcher (X), objet en main visible de tous,
barre rapide minimale (1–8 + molette, nom de l'objet). Feature de maison `loot_spots` (après `decor`) :
publie des emplacements (surface, pièce, type de pièce) via `ctx.publish`, sans connaître les objets.
`LootTable` par type de pièce + `LootPlacer` (déterministe : `house_id:spot`) ; ensemble des butins pris
tenu par l'hôte, respecté par le streaming des maisons et les arrivées tardives.
Exemples : `conserve`, `viande_crue`, `planches` (Barricade), `rechaud` (HeatSource), 2 tables de butin.
Tests : `test_survival_items` (piles, ajout/retrait, plein), `test_survival_loot` (même graine → même
butin, ids stables, jamais dans une cage d'escalier/porte, pris = absent après re-streaming), ramassage
concurrent (deux demandes, un seul gagnant) via les utilitaires réseau existants si possible.

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phase 1 du plan faite (survival/).
Tu réalises la PHASE 2 (objets, inventaire, ramassage, butin) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Objectifs :
- ItemDef + ItemComponent (composition) + composants Food (champs seulement), HeatSource, Barricade ;
  ItemStack (id, count, state) ; Inventory côté hôte, synchronisé au propriétaire par SurvivalSync.
- Pickup : corps + Interactable (« Ramasser <nom> », réutilise interaction/), routé vers l'hôte via
  net_route_interact ; premier arrivé servi. Lâcher (X, action `drop` ; G est pris). Objet en main diffusé à tous.
- Barre rapide minimale (1-8, molette, nom de l'objet en main) dans survival/ui/.
- Feature procgen/house/features/loot_spots/ (extends HouseFeature) + preload dans HouseFeatures.ORDER
  après decor : ne publie que des emplacements (lis .claude/rules/house.md ; ne pas casser test_house_*).
- LootTable (.tres par type de pièce) + LootPlacer déterministe (ctx.seed_for, id « house_id:spot ») ;
  butins pris tenus par l'hôte, respectés au streaming et pour les arrivées tardives (send_all_to).
- Exemples : conserve, viande_crue, planches, rechaud ; 2 tables (cuisine, autre).
Tests : test_survival_items, test_survival_loot (déterminisme, ids stables, placements valides, pris =
absent), ramassage concurrent. Commit « Survie : objets, inventaire et butin des maisons ».
```

### API livrée par la phase 2 (contrat pour les phases suivantes)
- `SurvivalGame.items` (`SurvivalItems`, nœud « Items ») : `inventory_of(peer)` (hôte : tous ; client :
  le sien), `local_inventory()`, `inventory_changed(peer)` (hôte, après toute modification par un autre
  système : renvoie l'inventaire au propriétaire et met à jour l'objet en main), `held[peer]`, `dropped`,
  `loot` ; demandes `pickup [clé]`, `drop [emplacement]`, `select [emplacement]`, `use [emplacement]` ;
  signal hôte `item_used(peer, slot, stack)` (après les composants), `message(text)` (joueur local).
  `SurvivalGame.hotbar` (`Hotbar`). Touches : 1-8 / molette (`slot_1..8`, `slot_next/prev`),
  X (`drop`), clic gauche (`use_item`).
- `ItemDef` (`id`, `name`, `description`, `icon`, `world_scene` ou `mesh` + `color`, `max_stack`, `tags`,
  `components`, `component(Script)`, `has_tag`, `make_visual()`). `ItemComponent` (hôte) :
  `init_state(stack, rng)` (à la création, rng de la graine pour le butin : maladies d'un aliment),
  `use(items: Node, peer, slot) -> bool` (clic gauche ; vrai = pris en charge). Composants livrés :
  `FoodComponent` (`nutrition`, `raw`, `diseases`), `HeatSourceComponent`, `BarricadeComponent`.
- `ItemStack` (`id`, `count`, `state`, `def()`, `can_merge`, `label()`, `to_array/from_array`) ;
  `Inventory` (`slots`, `selected`, `add -> reste`, `remove(slot, n)`, `can_add`, `count_of`,
  `is_full`, signal `changed`). `SurvivalRegistry` : `ITEMS`, `item(id)`, `LOOT`, `loot_table_for(type, surface)`.
- Butin : feature `procgen/house/features/loot_spots/` publie `ctx.data(LootSpotsFeature.KEY)` =
  `Array[LootSpot]` (`index`, `level`, `room`, `room_type`, `surface` floor|furniture, `position`, `yaw`).
  `LootPlacer` : `loot_at(house, spot)` (graine `ctx.seed_for("loot/<index>")`), clé `"<house_seed>:<index>"`,
  `available(key)`, `mark_taken(key)`, `taken` ; objets posés (`Pickup`) au chargement du détail.
  Objets lâchés : clé `"d:<n>"`. Le butin suit le nœud frère « World » (`World.generated`).

### Phase 3 — Nourriture, maladies, réchaud, vaccins, pilules
Composants `Food` (nutrition, maladies possibles, cru), `Consume`, `Vaccine`, `Cure` ; `DiseaseDef` à stades ;
action « Manger / Utiliser » (clic gauche, durée courte ; F = lampe, G = nouveau monde : pris) ; faim (`hunger_per_min`, famine) ;
contamination tirée par l'hôte à l'ingestion ; immunité vaccinale = effet ; `ItemRecipe` + actions
(`SetState`, `RemoveDiseases`, `Transform`, `ConsumeTool`) ; réchaud posable au sol, invite « [E] Cuire <x> ».
Pilules : objets à fort `nutrition` + `Consume` avec un + et un − (vue troublante) ; mélange optionnel.
Exemples : maladies `salmonelle`, `vers` ; vaccin `vaccin_digestif` ; 3 pilules (`rouge` : endurance + /
vision double −, `bleue` : ouïe + / teinte et ondulation −, `jaune` : vitesse + / tunnel et flou −) ;
recette `cuire`.
Tests : `test_survival_food` (nutrition, maladies portées par l'instance, cuisson retire celles
`removed_by_cooking`, vaccin empêche la contraction, stades et guérison, pilule = effets + et −).
Fin : manger cru peut rendre malade ; cuit au réchaud non ; vacciné non.

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phases 1-2 du plan faites.
Tu réalises la PHASE 3 (nourriture, maladies, réchaud, vaccins, pilules) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Objectifs :
- Composants Food (nutrition, diseases: DiseaseChance, raw), Consume (effets ajoutés/retirés), Vaccine,
  Cure. Maladies tirées à la création de l'aliment (graine pour le butin, RNG hôte sinon), stockées
  dans ItemStack.state.
- DiseaseDef + DiseaseStage (incubation, stades d'effets, guérison) ; immunité = StatusEffect.
- Action Manger/Utiliser (demande à l'hôte, durée courte, interruptible) ; faim et famine selon tuning.
- ItemRecipe + RecipeAction (SetState, RemoveDiseases, Transform, ConsumeTool) ; réchaud posable,
  invite « [E] Cuire <objet> » quand on vise le réchaud avec un aliment cru en main.
- Pilules : nutrition élevée, un + et un − (vue troublante via les stats de perception de la phase 1) ;
  shuffle_pill_colors (graine) si activé.
- Exemples : salmonelle, vers, vaccin_digestif, pilules rouge/bleue/jaune, recette cuire (aucun de plus).
Tests : test_survival_food (voir plan). Commit « Survie : nourriture, maladies, réchaud, vaccins, pilules ».
```

### API livrée par la phase 3 (contrat pour les phases suivantes)
- `SurvivalGame.food` (`SurvivalFood`, « Food », hôte) : prise = demande `use` sur un objet dont un composant
  est `consumable()` → `tuning.eat_seconds` (interrompue si l'objet en main change) → un exemplaire retiré →
  `on_consume(ConsumeContext)` de chaque composant ; `consume(peer, stack)` (sans délai), `contract(peer, id)`
  (immunité = effet actif au tag `vaccine_tag`, puis `infect_chance` au `rng` de l'hôte), `cure_tagged(peer,
  tags)`, `carrier_of(peer)` (`DiseaseCarrier` : `ids()`, `has`, `infect`, `cure`, `tick`), `pill_source(def)`,
  `pill_shuffle(seed)` (tag `pilule`, si `shuffle_pill_colors`) ; signaux `consumed(peer, stack)`, `infected(peer, def)`.
- `ItemComponent` : + `consumable()`, `on_consume(ctx)`. `ConsumeContext` (`peer`, `stack`, `add_satiety`,
  `add_health`, `apply_effect`, `remove_effects_tagged`, `expose(id)`, `cure(tags)`). Composants : `FoodComponent`
  (`nutrition`, `raw`, `cooked_name`, `diseases: Array[DiseaseChance]` tirées dans `init_state` →
  `state["diseases"]`, `diseases_of(stack)`), `ConsumeComponent` (`effects` souvent inline, `stacks`,
  `removes_tags`), `VaccineComponent` (`vaccine_tag`, `duration` → effet `immunite_<tag>`), `CureComponent` (`cures`).
- `DiseaseDef` (`id`, `infect_chance`, `incubation`, `stages: Array[DiseaseStage]` (nom, durée, `modifiers`,
  rampes), `removed_by_cooking`, `vaccine_tag`, `cured_by_tags`, `stage_at`, `stage_effect(i)` = effet
  « <id>/<i> » tags [maladie, <id>]). `SurvivalRegistry.DISEASES`, `disease(id)`, `RECIPES`.
- `ItemRecipe` (`prompt`, `tool_tag`, `target_tag`, `done_state`, `seconds` ÷ `HeatSource.speed`, `actions`) ;
  `RecipeAction.apply(stack, RecipeContext) -> ItemStack` : `SetStateAction(values)`,
  `RemoveDiseasesAction(cooking_only)`, `TransformAction(item, keep_state)`, `ConsumeToolAction(count)`.
  `SurvivalGame.recipes` (`SurvivalRecipes`, « Recipes ») : demande `craft [clé de l'outil posé, emplacement]`,
  `jobs`, `tick(dt)`, `recipe_for(outil, pile)`, signal `crafted`. Réchaud posé = lâché (X).
- `SurvivalItems` : + `verb_providers` (verbe sur un objet posé selon la main : `[invite, demande, args]`),
  `prompt_for(stack)`, `ground(key)`, `set_slot(peer, slot, stack)`, `consume_ground(key, n)`, `tell(peer, texte)`.
  `ItemStack.label()` : « Viande cuite » si `state.cooked` (maladies invisibles).
- `SurvivorStats` : la satiété s'écoule (`hunger_per_min` × `hunger_rate`) ; à 0 `is_starving()` et
  `starving_dps`. `starving_fatigue_mul` reste à appliquer avec la fatigue (phase 5).
- Exemples : maladies `salmonelle`, `vers` (viande crue 50 % / 30 %) ; `vaccin_digestif` ; pilules
  `pilule_rouge` (endurance + / vision double −), `pilule_bleue` (ouïe protégée + / teinte bleue et ondulation −),
  `pilule_jaune` (vitesse + / tunnel et flou −) ; recette `cuire`. Test : `test_survival_food`.

### Phase 4 — Maison sûre et barricade
`ShelterEvaluator` : par maison, liste de `ShelterCriterion` (lit le plan publié : porte d'entrée via
`FloorPlan.entrance_room`/ouvertures, trous du toit, ouvertures béantes du RDC) → `{ok, raisons}`.
`FrontDoor` : sur la porte d'entrée, `Interactable` « Barricader (2/3 critères) » ; pose avec un objet
à composant `Barricade` (durée), retrait possible de l'intérieur ; état hôte, diffusé, arrivées tardives.
`ShelterQuery.is_protected(player) -> niveau` (DEHORS / SOUS_TOIT / ABRI) pour la phase 5.
Exemples : 3 critères (`porte_entree`, `toit_intact`, `rdc_ferme`).
Tests : `test_survival_shelter` (sur plusieurs graines : critères cohérents avec le plan, au moins une
maison valide dans le rayon de départ, barricade posée → porte bloquée et monstres ne passent pas,
`is_protected` correct dedans/dehors).

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phases 1-2 du plan faites.
Tu réalises la PHASE 4 (maison sûre, barricade de la porte d'entrée) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Contexte : maisons dans procgen/house/ (lis .claude/rules/house.md) ; portes HouseDoor (net_set_open) ;
FloorPlan.entrance_room ; trous via la feature damage. Ne modifie le module maison que pour PUBLIER
des informations (ctx.publish), jamais pour y mettre de la logique de survie.
Objectifs :
- ShelterCriterion (script + .tres de paramètres) + SurvivalRegistry.CRITERIA ; exemples porte_entree,
  toit_intact, rdc_ferme.
- ShelterEvaluator (par maison, mis en cache) ; ShelterQuery.is_protected(player) -> DEHORS/SOUS_TOIT/ABRI.
- FrontDoor : Interactable sur la porte d'entrée, invite avec le score des critères ; pose avec un objet
  à composant Barricade (barricade_seconds), retrait depuis l'intérieur ; porte bloquée pour joueurs
  et monstres tant que barricadée ; état hôte diffusé (et send_all_to).
Tests : test_survival_shelter (voir plan). Commit « Survie : maison sûre et barricade ».
```

### API livrée par la phase 4 (contrat pour les phases suivantes)
- `SurvivalGame.shelter` (`SurvivalShelter`, « Shelter », chez tous) : `is_protected(joueur) ->
  ShelterQuery.Level` (`DEHORS` / `SOUS_TOIT` : dans une maison non sûre ou non barricadée / `ABRI` : maison
  sûre ET porte d'entrée barricadée), `house_at(pos)`, `report_of(maison)`, `is_barricaded(graine)`,
  `barricades` (graine -> id de l'objet), `door_of(graine)`, signal `barricade_changed(graine, objet)`.
  Demandes `barricade [graine]` (objet à `BarricadeComponent` en main, joueur DEDANS à `barricade_range`,
  porte fermée ; `BarricadeComponent.seconds` ou `barricade_seconds`, interrompue si la main change, s'il
  s'éloigne ou si la porte s'ouvre ; 1 exemplaire consommé), `unbarricade [graine]` (`unbarricade_seconds`,
  objet rendu). Diffusions `barricade [graine, id|&""]`, `shelter_state` à l'arrivée tardive.
  `SurvivalGame.bind_world(racine)` branche butin et abris sur chaque monde.
- Critères : `ShelterCriterion` (`id`, `name`, `reason`, `passes(maison) -> bool`, `evaluate -> {ok, reason}`),
  scripts `shelter/criteria/*.gd`, paramètres `shelter/defs/<id>.tres`, `SurvivalRegistry.CRITERIA`.
  Livrés : `porte_entree` (`FrontDoorCriterion` : battant de la porte d'entrée ouvert/entrouvert/fermé),
  `toit_intact` (`RoofIntactCriterion` : `DamageData.sky` vide, `allow_leaks`, `max_holes`), `rdc_ferme`
  (`GroundSealedCriterion` : murs extérieurs du RDC sans brèche basse `breach_max_bottom`, autre porte
  extérieure qui se ferme, fenêtre aux carreaux absents >= `window_missing_fraction` (1.0) sans planches ni
  volets fermés). Pure fonction de la graine : aucune synchro. ~40 % de maisons sûres.
- `ShelterEvaluator` (`report(maison)` en cache par graine, `evaluate` statique) -> `ShelterReport`
  (`passed`, `reasons`, `total`, `score()`, `ok()`, `score_text()` « 2/3 », `describe()` « Maison peu sûre
  (2/3) : toit troué »). `ShelterQuery` : `Level`, `LEVEL_NAMES`, `contains(maison, pos)`, `level_in`.
- `FrontDoor` (« FrontDoorShelter » sous la maison) : visée intérieure « Barricader (2/3 critères) » active
  seulement planches en main ; planches = `StaticBody3D` couche 1 contre la face intérieure (le battant bute,
  joueurs et créatures bloqués), invite « Retirer la barricade » (de l'intérieur seulement).
  Joueur local : en entrant dans une maison, message « Maison sûre (3/3) » / « Maison peu sûre … ».
- Réglages : `unbarricade_seconds`, `barricade_range`. Test : `test_survival_shelter` (dont mondes 1 et 42 :
  maison sûre à moins de 150 m du départ). Écart : `passes()` au lieu de `evaluate(house_info)` à surcharger.

### Phase 5 — Jour/nuit, soleil, mort, victoire
`DayCycle` (hôte : phase NUIT / AUBE / JOUR / CRÉPUSCULE, n° du jour, horloge diffusée) ; rendu du jour
(lumière éblouissante qui filtre par les ouvertures, sans casser la météo) ; `SunExposure` (dégâts selon
`ShelterQuery`, éblouissement = effet) ; fatigue/repos ; `RunState` (mort → spectateur, défaite si tous
morts, victoire à la fin du jour X, écran de fin, retour menu) ; départ après la camionnette existante.
Tests : `test_survival_cycle` (horloge accélérée : enchaînement des phases, compteur, dégâts du soleil
selon le niveau de protection, mort/spectateur, victoire et défaite, synchro horloge client).

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phases 1, 2 et 4 du plan faites.
Tu réalises la PHASE 5 (cycle jour/nuit, soleil, mort, victoire/défaite) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Contexte : ambiance nocturne actuelle (env/, weather/ : WeatherController, lune) ; camionnette d'intro
intro/van/ ; ShelterQuery de la phase 4.
Objectifs :
- DayCycle hôte (durées du tuning, phases NUIT/AUBE/JOUR/CRÉPUSCULE, n° du jour), diffusé aux clients.
- Rendu du jour : extérieur surexposé/éblouissant, rayons par les ouvertures ; la météo reste fonctionnelle.
- SunExposure : dégâts sun_dps_outside / sun_dps_roofed selon ShelterQuery, effet « ebloui ».
- Fatigue : montée (course, nuit), repos dans l'abri le jour (tuning).
- RunState : mort → spectateur (suit un coéquipier), défaite si tous morts, victoire à la fin du jour X ;
  écran de fin minimal, retour au menu. Le cycle démarre à la sortie de la camionnette.
Tests : test_survival_cycle (voir plan). Commit « Survie : cycle jour/nuit, soleil, victoire et défaite ».
```

### API livrée par la phase 5 (contrat pour les phases suivantes)
- `SurvivalGame.cycle` (`DayCycle`, « Cycle », chez tous, hôte = autorité) : `Phase` (NUIT / AUBE / JOUR /
  CREPUSCULE, `PHASE_NAMES`), `day` (1 = première nuit), `elapsed` (s depuis la tombée de la nuit), `phase`,
  `running`, `over`, `start()` (hôte ; automatique à la sortie de la camionnette : `watch_van` surveille
  `in_van()` de main), `set_clock(jour, t)`, `advance(dt)`, `phase_at(t)`, `phase_left()`, `is_sun_up()`
  (jour + crépuscule), `is_night()` (nuit + aube), `daylight()` 0..1 (rendu), `clock_text()` ; signaux
  `phase_changed(phase, jour)` (chez tous), `finished` (hôte, fin du jour `days_to_survive`). Journée =
  nuit (`night_seconds`, dont `dawn_warning_seconds` d'AUBE) puis jour (`day_seconds`, dont
  `dawn_warning_seconds` de CRÉPUSCULE). Diffusion `clock [jour, t, en cours, fini]` à chaque phase et
  toutes les `clock_sync_seconds` ; les clients extrapolent ; arrivée tardive.
- `SurvivalGame.sun` (`SunExposure`, « Sun », hôte) : soleil levé -> PV/s selon `is_protected` (`dps_for` :
  `sun_dps_outside` / `sun_dps_roofed` / 0) ; effet `sun_glare_effect` (`ebloui` : blanc, flou, ondulation,
  vitesse ×0,85) dehors seulement ; `levels[pair]` / `level_of_peer` (tous les `shelter_check_seconds`) ;
  `level_provider` (tests).
- `SurvivalGame.fatigue` (`SurvivalFatigue`, « Fatigue », hôte) : + `fatigue_sprint_per_min` en courant,
  + `fatigue_night_per_min` la nuit (× `fatigue_rate`, × `starving_fatigue_mul` en famine) ; − `rest_per_min`
  le jour, ABRI, immobile (`rest_max_speed`) ou accroupi ; au maximum `exhaustion_effect` (`epuisement`),
  retiré sous `exhaustion_recover_fraction`. `rate_of(stats)`, `is_resting(joueur)`.
- `SurvivalGame.run` (`RunState`, « Run », chez tous) : `dead`, `is_dead(pair)`, `local_dead()`, `is_over`,
  `won`, `end_day`, `kill(pair)` / `finish(gagné)` (hôte) ; PV à 0 -> diffusion `dead [pair]` (corps caché,
  sans collision, retiré du groupe `player`, `RunState.hide_body`) ; tous morts -> défaite ; `cycle.finished`
  -> victoire ; `run_end [gagné, jour]`, `run_state` à l'arrivée tardive ; signaux `player_died`, `ended`.
  `revive_enabled` : pas de réanimation (rien à réanimer encore).
- `SurvivalGame.spectator` (`Spectator`) : caméra de dos sur un coéquipier vivant (`spectator_distance`,
  raccourcie contre les murs), saut / clic gauche = suivant ; le joueur mort reste désactivé.
  `SurvivalGame.end_screen` (`EndScreen` : `show_result(gagné, jour, jours)`, « Retour au menu »).
  `SurvivalGame.cycle_hud` (`CycleHud` : horloge en haut + alertes de phase, `message_for`).
- `SurvivalGame.day_light` (`DayLight`, local, `process_priority` 100 : après la météo) : mélange vers le
  jour selon `daylight()` ce que la météo réécrit (lune -> soleil blanc bas `day_sun_energy` /
  `day_sun_elevation_deg`, rayons dans la brume volumétrique, ciel `day_sky_energy`, ambiance, brouillard
  blanc qui couvre le ciel) et, depuis les valeurs de base, exposition (`day_exposure` dehors,
  `day_indoor_exposure` dans une maison : l'extérieur brûle par les ouvertures), halo, saturation ;
  rendu de nuit exact à `daylight() = 0` ; `apply(d)`, `environment`/`sun` (tests, scène sans météo).
- Réglages ajoutés : `clock_sync_seconds`, `spectator_distance`, `sun_glare_effect`, `shelter_check_seconds`,
  `rest_max_speed`, `exhaustion_effect`, `exhaustion_recover_fraction`, groupe « Jour (rendu) » (`dawn_glow`,
  `daylight_ramp_seconds`, `day_*`). Test : `test_survival_cycle`.

### Phase 6 — Directeur d'événements
`Director` (hôte, tick ~2 s) : budget d'intensité croissant par jour, tirage pondéré parmi les événements
éligibles (conditions, `min_day`, cooldown, `max_per_night`, `allow_day`), `weight_per_day`.
`DirectorContext` (positions, maisons, distances au groupe, effets, météo, jour). `PMSpawner` : méthode
publique `spawn_near(player, distance, seed)` et minuterie automatique désactivable (le directeur la
remplace). Météo via `WeatherController.set_preset` (déjà choisie par l'hôte).
Exemples : `rodeur_isole` (joueur à > 30 m du groupe dans une maison → monstre procédural près de lui),
`orage` (intempérie à partir du jour 2), `bruit_porte` (le jour, `allow_day`, son sur la barricade),
`vague` (plusieurs monstres, jour ≥ 4).
Tests : `test_survival_director` (RNG fixée : conditions, cooldown, escalade mesurable du jour 1 au jour 7,
isolé → événement ciblé sur lui, pas d'événement hors `allow_day` le jour, monstres et météo déclenchés).

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phases 1-5 du plan faites.
Tu réalises la PHASE 6 (directeur d'événements) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Contexte : monsters/procedural/game/pm_spawner.gd (apparitions procédurales, hôte, PMSpawnSync),
MonsterRegistry (grand_maigre), weather/ (WeatherController.set_preset, presets via WeatherRegistry).
Lis .claude/rules/monsters.md et weather.md.
Objectifs :
- DirectorEvent, EventCondition, EventAction (scripts paramétrés + .tres) ; Director hôte : budget
  croissant par jour, tirage pondéré, cooldown, max_per_night, allow_day, weight_per_day.
- Conditions : PlayerIsolated(distance, in_house), IsNight, DayAtLeast, WeatherIs, PlayerHasEffect.
- Actions : SpawnProcMonster (ajoute PMSpawner.spawn_near + interrupteur de la minuterie auto),
  SpawnMonsterDef, SetWeather, PlaySound3D, ApplyEffect.
- Exemples : rodeur_isole, orage, bruit_porte, vague.
- Journal de débogage du directeur (print court derrière un drapeau du tuning).
Tests : test_survival_director (voir plan) ; test_procedural_spawner reste vert.
Commit « Survie : directeur d'événements ».
```

### API livrée par la phase 6 (contrat pour les phases suivantes)
- `SurvivalGame.director` (`Director`, « Director », décisions sur l'hôte) : toutes les
  `director_tick_seconds`, `snapshot()` -> `DirectorContext`, puis `step(ctx, dt)` : budget
  (`budget_rate(jour)` = `director_budget_per_min` + `director_budget_per_min_per_day` × (jour − 1),
  plafond `director_budget_max`), `candidates(ctx)` (jour/`allow_day`/`allow_night`, `cooldown`,
  `max_per_night` par journée, conditions), tirage pondéré d'un événement `pending`, déclenché quand le
  budget couvre son `cost` ; `fire(e, ctx, joueur)`, `history` ([t, jour, id, pair]), signal `fired`,
  `director_grace_seconds` sans rien au début, `director_log` (print). `reset()` à chaque monde.
  Escalade : budget/min, `weight_per_day`, `min_day`, et rythme des apparitions ambiantes.
- **PMSpawner piloté** (un seul système d'apparitions) : `auto_spawn`, `spawn_interval`,
  `spawn_near(joueur, distance, graine = -1)` ; le directeur règle `spawn_interval =
  ambient_interval(jour)` (`ambient_spawn_seconds` 30 s au jour 1 × `ambient_spawn_day_mul` par jour,
  plancher `ambient_spawn_min_seconds`) et coupe la minuterie soleil levé (`ambient_spawn_in_daylight`).
- `DirectorContext` (données pures, remplissable à la main) : `day`, `sun_up`, `players` (vivants),
  `peers`, `houses`, `levels` (ShelterQuery), `doors` (centre de la porte d'entrée), `effects` (ids et
  tags), `weather` ; `group_distance(p)`, `house_of`, `level_of`, `has_effect`, `weather_name`, `any_player`.
- `DirectorEvent` (`director/defs/<id>.tres` + 1 ligne `SurvivalRegistry.EVENTS`, couvert par
  `test_survival_registry`) : `weight`, `weight_per_day`, `min_day`, `max_day`, `cooldown`,
  `max_per_night`, `cost`, `allow_day`, `allow_night`, `target` (GROUP / PLAYER), `conditions`, `actions`.
  `EventCondition` (`test(ctx, joueur)`, `required` : sinon bonus `weight_mul` quand elle passe, `negate`) :
  `PlayerIsolatedCondition` (`distance`, `in_house`, `solo_counts`), `IsNightCondition`,
  `DayAtLeastCondition`, `WeatherIsCondition` (`presets`), `PlayerHasEffectCondition` (`effect` : id ou
  tag), `PlayerShelteredCondition` (`min_level`). `EventAction` (`run(ctx, joueur)`, via `ctx.director` :
  `DirectorBase`) : `SpawnProcMonsterAction` (`distance`, `count`, `gene_min`/`gene_max` : graine tirée
  jusqu'à un génome conforme = monstre « spécifique »), `SpawnMonsterDefAction` (`def`, `distance`),
  `SetWeatherAction` (`preset`, `transition`, `duration` puis retour à la météo d'avant),
  `PlaySound3DAction` (sur la porte d'entrée, répétitions), `ApplyEffectAction` (`effect_id`, `everyone`).
- Réseau : météo par `WeatherController.set_preset` (déjà relayée par main) ; `DirectorFx` (« Fx ») diffuse
  `dir_sound` et `dir_monster` (monstres de base sous `Director/Fx/Monsters/DM<n>`, arrivées tardives).
- Exemples : `rodeur_isole` (nuit, jour ≥ 2, joueur à > 30 m du groupe DANS une maison -> monstre
  agressif et curieux à 15 m de lui), `orage` (jour ≥ 2, pas déjà d'orage -> orage 200 s), `bruit_porte`
  (soleil levé seulement, joueur dans un abri barricadé -> coups sourds sur sa porte), `vague` (jour ≥ 4,
  3 monstres à 35 m, ×2,5 plus probable sous l'orage). Test : `test_survival_director`.
- Écarts : événements dans `director/defs/` (et non `events/`) pour la vérification du registre ;
  `DirectorBase` sépare l'interface des actions (évite une référence circulaire registre <-> directeur).

### Phase 7 — Armes
Composant `Weapon` (corps à corps et lancer ; dégâts, portée, cadence, bruit, usure) ; `WeaponController`
(attaque locale → demande à l'hôte → raycast/forme côté hôte → `Hit`) ; `Monster.apply_hit(hit)` :
étourdit/fait fuir (ou santé si `monsters_killable`) ; le bruit alerte la perception des monstres
existante ; geste d'attaque. Exemples : `barre_de_fer`, `couteau`, `bouteille` (lancer, bruit de diversion).
Tests : `test_survival_weapons` (portée, cadence, usure, monstre touché étourdi puis reprend, bruit
perçu, autorité hôte).

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phases 1-6 du plan faites.
Tu réalises la PHASE 7 (armes) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Contexte : monsters/_base/ (Monster à états, MonsterPerception, MonsterNetSync, INTEGRATION.md) et
monstres procéduraux (ProcMonster) ; lis .claude/rules/monsters.md.
Objectifs :
- Composant Weapon (melee/lancer, dégâts, portée, cadence, bruit, usure) ; WeaponController :
  clic gauche avec une arme en main → demande à l'hôte → résolution côté hôte → Hit.
- Point d'impact générique Monster.apply_hit(hit) (état étourdi/fuite ; santé seulement si
  tuning.monsters_killable), valable pour monstres de base et procéduraux, synchronisé.
- Bruit d'attaque/impact transmis à la perception des monstres.
- Exemples : barre_de_fer, couteau, bouteille (lancer, diversion).
Tests : test_survival_weapons (voir plan) ; tests monstres existants verts.
Commit « Survie : armes ».
```

### API livrée par la phase 7 (contrat pour les phases suivantes)
- `SurvivalGame.weapons` (`SurvivalWeapons`, « Weapons », chez tous, hôte = autorité) : demande
  `attack [emplacement, origine, direction]` (visée du client acceptée à `weapon_aim_slack` m de sa tête,
  sinon caméra vue par l'hôte) ; la demande `use` d'une arme y mène aussi (`WeaponComponent.use`, visée de
  l'hôte). `attack(pair, emplacement, visée) -> bool` (hôte : arme en main, vivant, cadence `cooldown` par
  pair sur `clock`), `aim_of`, `tick(dt)` (objets en vol `flying`), `ready_at`, `health` ; signaux hôte
  `attacked(pair, objet, cible)`, `monster_hit(pair, cible, MonsterHit)`. Diffusions `weapon_fx [pair, objet,
  genre, départ, arrivée, touché, vitesse, durée]` et `monster_down [chemin]` (`monsters_killable`).
- `WeaponComponent` (`items/components/weapon.gd`) : `kind` MELEE / THROW, `reach`, `cone_degrees`,
  `cooldown`, `stun`, `flee`, `knockback`, `damage`, `noise` (rayon d'impact entendu), `miss_noise`,
  `impact_sound` (+ volume, hauteur), `durability` (state `wear`, cassée = retirée + message ; lancer =
  toujours consommé), `throw_speed`, `throw_lift`, `gesture` ; `of(pile)`, `wear_of(pile)`.
- `MonsterTargets` : `all(arbre)` (groupe `MonsterHit.GROUP`), `center_of`, `radius_of`, `pick_melee`
  (portée jusqu'à la surface, cône, rien de solide entre), `noise(arbre, point, rayon)` (monstres de base :
  `alert_to` dans le rayon ; procéduraux : `PMWorld.emit_noise`). `WeaponThrow` : `simulate` (cloche, premier
  obstacle ou monstre), `position_at` (rejoué à l'identique par `WeaponFx`).
- Côté monstres (générique, hors survie) : `MonsterHit` (`monsters/_base/monster_hit.gd` : `origin`,
  `direction`, `stun`, `flee`, `knockback`, `damage`, `attacker`) ; `Monster.apply_hit(hit)` -> état `HIT`
  (`states/state_hit.gd` : recul, sens coupés, tremble, puis fuit loin du coup, puis WANDER ; ignoré pendant
  une saisie) ; `ProcMonster.apply_hit(hit)` -> `PMBrain.on_hit` (état `STUNNED` visage caché, puis `FLEE`
  au moins `flee` s) ; faux chez une marionnette. `PMWorld.emit_noise(point, rayon)` (`PMGameWorld` : rayon
  réel). Démarche saccadée de `Monster` sortie dans `MonsterStutter` (place sous le plafond de lignes).
- Local : `WeaponController` (« Controller », `_input` avant la barre rapide : arme en main + clic gauche ->
  geste tout de suite, demande `attack`) ; `WeaponFx` (« Fx » : geste des autres joueurs, arme qui frappe
  `swing`, bouteille en vol, son d'impact). Geste `strike` (animation native « Punch_Left » des personnages,
  ajoutée à `CharacterRoster.ANIMS`, `tools/bake_character_anims.gd` relancé, `FirstPersonArms`).
- Exemples : `barre_de_fer` (assomme 2,5 s, gros recul, impact entendu à 14 m, usure 80), `couteau`
  (rapide, étourdit peu mais fait fuir 6 s, discret, usure 30 ; aussi en cuisine), `bouteille` (lancer en
  cloche, se brise, fracas entendu à 25 m : diversion ; coup direct = étourdi). Ajouter une arme =
  `items/defs/weapons/<id>.tres` (ItemDef + WeaponComponent) + 1 ligne `ITEMS` (+ table de butin).
- Réglages : `monster_health`, `weapon_aim_slack`. Test : `test_survival_weapons`.
- Écarts : pas de `survival/weapons/hit.gd` : le coup est `MonsterHit`, défini côté monstres (le
  receveur possède son contrat, les monstres ne dépendent pas de la survie).

### Phase 8 — HUD, inventaire, état, guide d'ajout
Inventaire plein écran (Tab : emplacements, détails, utiliser, combiner, lâcher), indicateurs d'état
discrets et diégétiques (santé, faim, fatigue, endurance, icônes d'effets), jour/heure et alerte d'aube,
statut de l'abri vu depuis la porte, notifications courtes. Guide `survival/AJOUTER.md` (gabarits de la
section 2, vérifiés contre le code final). Nettoyage : valeurs en dur → tuning.
Tests : `test_survival_ui` (instanciation headless, reflète un inventaire/profil donné, navigation clavier).

**Prompt agent**
```
Projet Godot 4.7 C:\Users\natha\Documents\Godot\Workspace\horreur. Phases 1-7 du plan faites.
Tu réalises la PHASE 8 (HUD/UI et guide d'ajout) de docs/survie/PLAN.md.
CONTRAINTES : lis et respecte le bloc « CONTRAINTES » de la section 4 du plan (commit, push, tests).
Objectifs :
- Inventaire (Tab) : emplacements, détail d'objet, utiliser/combiner/lâcher (demandes à l'hôte),
  souris bloquée/rendue proprement, compatible menu pause.
- État : santé, faim, fatigue, endurance, icônes d'effets actifs (sobre, horreur) ; jour/heure,
  alerte d'aube ; statut de l'abri ; notifications courtes.
- survival/AJOUTER.md : gabarits exacts objet/effet/maladie/interaction/événement/critère, vérifiés
  en ajoutant puis retirant un exemple de chaque.
- Repère toute valeur en dur restante dans survival/ et déplace-la dans SurvivalTuning.
Tests : test_survival_ui ; suite complète verte. Commit « Survie : HUD, inventaire et guide d'ajout ».
```

### API livrée par la phase 8 (phase livrée)
- Interface du joueur local, `survival/ui/` (style commun `HudStyle` : teintes de `InteractionPrompt` et
  `MenuStyle`, texte à contour, fonds translucides ; couches 5 / 30, toutes au-dessus de `PerceptionFX`
  (-1) : ivresse, pilules, éblouissement restent visibles et ne sont jamais recouverts d'un fond opaque).
  `SurvivalGame` : `hotbar`, `status_hud`, `cycle_hud`, `notifications`, `inventory_screen`, `end_screen`.
  - `Hotbar` (bas, centre) : cases translucides, case en main cerclée, nom de l'objet en main ; opacité
    de repos `hud_idle_alpha`, pleine `hud_wake_seconds` après un changement. Plus de messages (-> `Notifications`).
  - `StatusHud` (bas, gauche) : jauges fines Santé / Faim / Fatigue / Endurance (endurance seulement
    entamée), rouges sous `hud_low_fraction` ; au-dessus, effets actifs « Ivresse ×2  45 s » (maladie en
    vert, teinte de l'effet sinon). `values()`, `effect_texts()`, `is_low`, `badge_text`.
  - `CycleHud` (haut, gauche) : « Jour 2/7 · Nuit · 8:41 » + statut d'abri (`shelter_text` : « Dehors : le
    soleil tue », « Maison peu sûre (2/3) », « Maison sûre (3/3) · barricadez la porte », « À l'abri ·
    porte barricadée ») ; alertes de phase en haut au centre (`phase_alert_seconds`) ; à l'aube, hors abri,
    compte à rebours « À l'abri !  0:24 » qui pulse. Le statut vu depuis la porte reste l'invite
    `FrontDoor` (« Barricader (2/3 critères) »).
  - `Notifications` : pile de messages courts au-dessus de la barre (`items.message`, messages d'abri,
    de recettes, de l'hôte) ; `notify_seconds`, `notify_fade_seconds`, `notify_max` ; doublon = relancé.
  - `InventoryScreen` (action `inventory` = Tab) : panneau translucide au centre, cases + détail
    (`ItemDetails` : description, cru/cuit, usure, usages ; maladies seulement si `show_food_diseases`) ;
    Entrée = utiliser (consommable) ou prendre en main, `combine` (C) puis une autre case = recette
    (l'une sert d'outil à l'autre) ou rangement (`move`), X = lâcher, flèches/ZQSD/1-8, Tab/Échap ferme
    (Échap annule d'abord « combiner ») ; souris : clic, double-clic, boutons. Souris rendue et joueur figé
    pendant l'ouverture ; ne s'ouvre pas sous la pause et bloque Échap ; fermé à la mort / fin de partie.
  - `EndScreen` au style `MenuStyle`.
- Réseau / logique : `SurvivorStats.badges()` (effets nommés : [id, piles, reste, nom, maladie, teinte]),
  envoyés au propriétaire avec le profil (`_rpc_profile` + 4e argument), signal `effects_changed`,
  endurance max reçue ; demande `move [de, vers]` (`Inventory.move` : case vide, pile complétée ou
  échange) ; demande `combine [outil, objet]` (`SurvivalRecipes`, recette `ItemRecipe.in_inventory`,
  sinon « Posez d'abord … au sol ») ; `SurvivalRecipes.recipes`, `find()`.
- Réglages : groupe « Interface » (`local_house_check_seconds`, `notify_*`, `phase_alert_seconds`,
  `hud_idle_alpha`, `hud_wake_seconds`, `hud_low_fraction`, `hud_wake_delta`) ; valeurs du rendu du jour
  sorties de `DayLight` (`day_fog_energy`, `day_glow_intensity`, `day_glow_bloom`, `day_saturation`,
  `day_adapt_speed`). Restent en dur : géométrie / mise en page (marges, tailles de cases, épaisseur des
  planches, pas de simulation du lancer).
- Guide `survival/AJOUTER.md` : objet, aliment, maladie (+ remède), pilule, vaccin, recette (+ action),
  arme, effet (+ comportement), événement (+ condition, action), critère d'abri, table de butin ;
  chemins exacts et exemples à copier ; `test_survival_ui` charge chaque bloc `tres` et compile chaque
  bloc `gdscript` du guide. Touches : Tab inventaire, C combiner. Test : `test_survival_ui`.
