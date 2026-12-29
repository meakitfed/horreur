# Ajouter du contenu à la survie

Tout se fait avec **un fichier + une ligne de registre**. Aucun code à toucher pour un objet, un
aliment, une maladie, une pilule, un vaccin, une recette, une arme, un effet, un événement, un
critère d'abri ou une table de butin.

Règles communes :
- Copier l'exemple, le coller dans un **nouveau** fichier au chemin indiqué, changer `id` (unique,
  minuscules, sans espace), `name`, les valeurs.
- Ajouter la ligne `preload(...)` dans la liste indiquée de `survival/survival_registry.gd`.
- Vérifier : `godot --headless --path . --import` puis
  `godot --headless --path . --fixed-fps 120 -s res://tests/run_all.gd -- test_survival_registry`
  (échoue si un `.tres` d'un dossier `defs/` n'est pas enregistré, ou si un id est en double).
- Tout est aussi éditable dans l'inspecteur de Godot (ouvrir le `.tres`).
- Les blocs `tres` et `gdscript` de ce guide sont chargés et compilés par `test_survival_ui` : ils
  restent conformes au code.

Valeurs utiles :
- `op` d'un modificateur : `0` = ADD (ajoute), `1` = MUL (multiplie), `2` = MAX (au moins).
- Stats (`survival/ids.gd`) : vue `vision_blur`, `vision_wobble`, `vision_double`, `vision_tunnel`,
  `vision_tint` (+ `tint_color`), `vision_dark` (0..1) ; ouïe `hearing_muffle`, `hearing_ring` (0..1) ;
  corps `move_mul`, `sprint_mul`, `can_sprint`, `stamina_max`, `stamina_regen` ; métabolisme
  `hunger_rate`, `fatigue_rate`, `health_regen` (multiplicateurs, base 1 ; `health_regen` base 0, PV/s).
- `stack_mode` d'un effet : `0` = REFRESH, `1` = ADD (piles), `2` = INDEPENDENT.
- Types de pièce (`room_types` d'une table) : 0 entrée, 1 couloir, 2 salon, 3 cuisine, 4 chambre,
  5 salle de bain, 6 débarras, 7 escalier, 8 cave.
- Réglages globaux (durées, dégâts du soleil, faim, HUD…) : `survival/data/tuning.tres`.

---

## 1. Objet (générique)

Fichier : `survival/items/defs/<catégorie>/<id>.tres` (catégories : `food`, `meds`, `pills`, `tools`,
`weapons`, `barricade`). Registre : `ITEMS`. Pour qu'il apparaisse dans les maisons : section 11.

Exemple : une porte de placard qui sert de barricade (`items/defs/barricade/porte_placard.tres`).
Sans `mesh`, l'objet au sol est une petite boîte de la couleur `color` ; `world_scene` permet une
vraie scène 3D.

```tres
[gd_resource type="Resource" script_class="ItemDef" format=3]

[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/items/item_component.gd" id="2_comp"]
[ext_resource type="Script" path="res://survival/items/components/barricade.gd" id="3_barricade"]

[sub_resource type="Resource" id="barricade"]
script = ExtResource("3_barricade")
seconds = 8.0
strength = 60.0

[sub_resource type="BoxMesh" id="mesh"]
size = Vector3(0.6, 0.03, 0.9)

[resource]
script = ExtResource("1_def")
id = &"porte_placard"
name = "Porte de placard"
description = "Lourde et maladroite, mais elle tiendra la porte."
mesh = SubResource("mesh")
color = Color(0.5, 0.42, 0.32, 1)
max_stack = 1
tags = Array[StringName]([&"barricade"])
components = Array[ExtResource("2_comp")]([SubResource("barricade")])
```
Ligne de registre :
```text
	preload("res://survival/items/defs/barricade/porte_placard.tres"),
```
Composants disponibles (`survival/items/components/`, à combiner librement dans `components`) :
`food.gd` (manger), `consume.gd` (effets à la prise), `vaccine.gd`, `cure.gd` (remède),
`heat_source.gd` (réchaud), `barricade.gd`, `weapon.gd`, `companion_food.gd` (valeur d'un aliment pour le
chien, sinon `nutrition`), `toy.gd` (balle à lancer). Étiquette `bandage` : soigne le chien. Nouveau composant : un script
`extends ItemComponent` (surcharger `consumable()`, `on_consume(ctx)` ou `use(items, peer, slot)`).

## 2. Aliment

Fichier : `survival/items/defs/food/<id>.tres`, registre `ITEMS`. `nutrition` = satiété rendue
(sur 100). `raw = true` : à cuire (tag `raw_food` pour la recette « Cuire », `cooked_name` après
cuisson). Maladies possibles : section 3.

```tres
[gd_resource type="Resource" script_class="ItemDef" format=3]

[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/items/item_component.gd" id="2_comp"]
[ext_resource type="Script" path="res://survival/items/components/food.gd" id="3_food"]

[sub_resource type="Resource" id="food"]
script = ExtResource("3_food")
nutrition = 15.0
raw = false

[sub_resource type="BoxMesh" id="mesh"]
size = Vector3(0.12, 0.04, 0.08)

[resource]
script = ExtResource("1_def")
id = &"biscuits"
name = "Biscuits"
description = "Un paquet entamé, un peu mou."
mesh = SubResource("mesh")
color = Color(0.75, 0.6, 0.35, 1)
max_stack = 4
tags = Array[StringName]([&"food"])
components = Array[ExtResource("2_comp")]([SubResource("food")])
```
Ligne : `preload("res://survival/items/defs/food/biscuits.tres"),` dans `ITEMS`.

## 3. Maladie (+ remède)

Fichier : `survival/diseases/defs/<id>.tres`, registre `DISEASES`. `infect_chance` : chance de
l'attraper en mangeant un aliment qui la porte ; `incubation` (s) ; `stages` : stades successifs
(durée + modificateurs : ce que le joueur ressent, nom affiché dans le HUD) ; `removed_by_cooking` ;
`vaccine_tag` (vaccin qui protège, section 5) ; `cured_by_tags` (remèdes qui guérissent).

```tres
[gd_resource type="Resource" script_class="DiseaseDef" format=3]

[ext_resource type="Script" path="res://survival/diseases/disease_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/diseases/disease_stage.gd" id="2_stage"]
[ext_resource type="Script" path="res://survival/effects/stat_modifier.gd" id="3_mod"]

[sub_resource type="Resource" id="m1"]
script = ExtResource("3_mod")
stat = &"vision_blur"
op = 0
value = 0.25

[sub_resource type="Resource" id="m2"]
script = ExtResource("3_mod")
stat = &"move_mul"
op = 1
value = 0.8

[sub_resource type="Resource" id="fievre"]
script = ExtResource("2_stage")
name = "Fièvre"
duration = 240.0
modifiers = Array[ExtResource("3_mod")]([SubResource("m1"), SubResource("m2")])

[resource]
script = ExtResource("1_def")
id = &"botulisme"
name = "Botulisme"
description = "Une conserve bombée n'aurait pas dû être ouverte."
infect_chance = 0.8
incubation = 120.0
stages = Array[ExtResource("2_stage")]([SubResource("fievre")])
removed_by_cooking = false
vaccine_tag = &"vaccin_digestif"
cured_by_tags = Array[StringName]([&"antibiotique"])
```
Brancher la maladie sur un aliment : dans son `FoodComponent`, ajouter une `DiseaseChance` (comme
`items/defs/food/viande_crue.tres`) :
```text
[ext_resource type="Script" path="res://survival/diseases/disease_chance.gd" id="4_chance"]
[ext_resource type="Resource" path="res://survival/diseases/defs/botulisme.tres" id="5_botu"]
[sub_resource type="Resource" id="d1"]
script = ExtResource("4_chance")
disease = ExtResource("5_botu")
chance = 0.1
... puis dans le sub_resource du FoodComponent :
diseases = Array[ExtResource("4_chance")]([SubResource("d1")])
```
Remède : un objet (section 1, catégorie `meds`) avec un `CureComponent` :
```tres
[gd_resource type="Resource" script_class="ItemDef" format=3]

[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/items/item_component.gd" id="2_comp"]
[ext_resource type="Script" path="res://survival/items/components/cure.gd" id="3_cure"]

[sub_resource type="Resource" id="cure"]
script = ExtResource("3_cure")
cures = Array[StringName]([&"antibiotique"])

[resource]
script = ExtResource("1_def")
id = &"antibiotiques"
name = "Antibiotiques"
description = "Une plaquette périmée depuis peu."
color = Color(0.9, 0.9, 0.85, 1)
max_stack = 4
tags = Array[StringName]([&"meds"])
components = Array[ExtResource("2_comp")]([SubResource("cure")])
```

## 4. Pilule

Fichier : `survival/items/defs/pills/<id>.tres`, registre `ITEMS`. Une pilule = `FoodComponent`
(nourrit beaucoup) + `ConsumeComponent` avec **un effet inline** qui mélange un + et un −. Garder le
tag `pilule` (mélange des couleurs si `shuffle_pill_colors`). Le `name` de l'effet est affiché dans
le HUD (« Verte 2:30 »).

```tres
[gd_resource type="Resource" script_class="ItemDef" format=3]

[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/items/item_component.gd" id="2_comp"]
[ext_resource type="Script" path="res://survival/items/components/food.gd" id="3_food"]
[ext_resource type="Script" path="res://survival/items/components/consume.gd" id="4_consume"]
[ext_resource type="Script" path="res://survival/effects/stat_modifier.gd" id="5_mod"]
[ext_resource type="Script" path="res://survival/effects/status_effect.gd" id="6_effect"]

[sub_resource type="Resource" id="plus"]
script = ExtResource("5_mod")
stat = &"health_regen"
op = 0
value = 0.3

[sub_resource type="Resource" id="moins"]
script = ExtResource("5_mod")
stat = &"vision_tint"
op = 0
value = 0.5

[sub_resource type="Resource" id="effect"]
script = ExtResource("6_effect")
id = &"pilule_verte"
name = "Verte"
duration = 150.0
stack_mode = 1
max_stacks = 2
modifiers = Array[ExtResource("5_mod")]([SubResource("plus"), SubResource("moins")])
ramp_in = 8.0
ramp_out = 20.0
tags = Array[StringName]([&"pilule", &"drogue", &"vue"])
tint_color = Color(0.4, 1, 0.5, 1)

[sub_resource type="Resource" id="food"]
script = ExtResource("3_food")
nutrition = 60.0

[sub_resource type="Resource" id="consume"]
script = ExtResource("4_consume")
effects = Array[ExtResource("6_effect")]([SubResource("effect")])

[sub_resource type="SphereMesh" id="mesh"]
radius = 0.012
height = 0.024

[resource]
script = ExtResource("1_def")
id = &"pilule_verte"
name = "Pilule verte"
description = "Les plaies se referment… et tout devient vert."
mesh = SubResource("mesh")
color = Color(0.2, 0.7, 0.3, 1)
max_stack = 6
tags = Array[StringName]([&"pilule", &"drogue"])
components = Array[ExtResource("2_comp")]([SubResource("food"), SubResource("consume")])
```

## 5. Vaccin

Fichier : `survival/items/defs/meds/<id>.tres`, registre `ITEMS`. Protège pendant `duration` (s)
contre toute maladie dont `vaccine_tag` est le même (effet « Immunité » visible dans le HUD).

```tres
[gd_resource type="Resource" script_class="ItemDef" format=3]

[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/items/item_component.gd" id="2_comp"]
[ext_resource type="Script" path="res://survival/items/components/vaccine.gd" id="3_vaccine"]

[sub_resource type="Resource" id="vaccine"]
script = ExtResource("3_vaccine")
vaccine_tag = &"vaccin_fievre"
duration = 1200.0

[sub_resource type="CylinderMesh" id="mesh"]
top_radius = 0.012
bottom_radius = 0.012
height = 0.12

[resource]
script = ExtResource("1_def")
id = &"vaccin_fievre"
name = "Vaccin contre la fièvre"
description = "Une ampoule trouble."
mesh = SubResource("mesh")
color = Color(0.85, 0.8, 0.6, 1)
max_stack = 3
tags = Array[StringName]([&"meds", &"vaccine"])
components = Array[ExtResource("2_comp")]([SubResource("vaccine")])
```

## 6. Recette (objet + objet)

Fichier : `survival/recipes/defs/<id>.tres`, registre `RECIPES` (essayées dans l'ordre). Un outil
(`tool_tag`) agit sur un objet (`target_tag`) pendant `seconds` (÷ vitesse d'une source de chaleur),
puis les `actions` s'appliquent à la pile. Par défaut l'outil doit être **posé au sol** (X) et visé
avec l'objet en main (« [E] Cuire Viande crue ») ; `in_inventory = true` permet aussi de le faire dans
l'inventaire (Tab, C sur l'un puis sur l'autre). `done_state` : état qui signifie « déjà fait ».

Actions (`survival/recipes/actions/`) : `set_state.gd` (`values`), `remove_diseases.gd`
(`cooking_only`), `transform.gd` (`item`, `keep_state`), `consume_tool.gd` (`count`).

```tres
[gd_resource type="Resource" script_class="ItemRecipe" format=3]

[ext_resource type="Script" path="res://survival/recipes/item_recipe.gd" id="1_recipe"]
[ext_resource type="Script" path="res://survival/recipes/recipe_action.gd" id="2_action"]
[ext_resource type="Script" path="res://survival/recipes/actions/set_state.gd" id="3_set"]
[ext_resource type="Script" path="res://survival/recipes/actions/remove_diseases.gd" id="4_clean"]

[sub_resource type="Resource" id="a1"]
script = ExtResource("3_set")
values = {
"cooked": true
}

[sub_resource type="Resource" id="a2"]
script = ExtResource("4_clean")
cooking_only = true

[resource]
script = ExtResource("1_recipe")
id = &"griller"
prompt = "Griller"
tool_tag = &"heat_source"
target_tag = &"raw_food"
done_state = "cooked"
seconds = 12.0
in_inventory = false
actions = Array[ExtResource("2_action")]([SubResource("a1"), SubResource("a2")])
```
Nouvelle action : `survival/recipes/actions/<nom>.gd`, puis la référencer comme `set_state.gd`
ci-dessus :
```gdscript
class_name HalveCountAction
extends RecipeAction
## Exemple : ne garde que la moitié de la pile (arrondie au-dessus).


func apply(stack: ItemStack, _ctx: RecipeContext) -> ItemStack:
	stack.count = maxi(ceili(stack.count / 2.0), 1)
	return stack
```

## 7. Arme

Fichier : `survival/items/defs/weapons/<id>.tres`, registre `ITEMS` (+ une table de butin, section
11). `kind` : `0` = corps à corps, `1` = lancer (`throw_speed`, `throw_lift`). `stun` / `flee` (s) :
étourdi puis fuite ; `noise` : rayon (m) où les monstres entendent l'impact ; `durability` : coups
avant de casser (0 = incassable) ; `damage` ne compte que si `monsters_killable` (tuning).

```tres
[gd_resource type="Resource" script_class="ItemDef" format=3]

[ext_resource type="Script" path="res://survival/items/item_def.gd" id="1_def"]
[ext_resource type="Script" path="res://survival/items/item_component.gd" id="2_comp"]
[ext_resource type="Script" path="res://survival/items/components/weapon.gd" id="3_weapon"]
[ext_resource type="AudioStream" path="res://assets/audio/steps/wood01.ogg" id="4_sound"]

[sub_resource type="Resource" id="weapon"]
script = ExtResource("3_weapon")
kind = 0
reach = 1.8
cone_degrees = 30.0
cooldown = 1.1
stun = 2.0
flee = 3.0
knockback = 2.5
damage = 40.0
noise = 12.0
miss_noise = 0.0
impact_sound = ExtResource("4_sound")
impact_volume_db = 0.0
impact_pitch = 0.7
durability = 60
gesture = &"strike"

[sub_resource type="BoxMesh" id="mesh"]
size = Vector3(0.03, 0.03, 0.6)

[resource]
script = ExtResource("1_def")
id = &"pied_de_biche"
name = "Pied-de-biche"
description = "Lourd, bruyant, efficace."
mesh = SubResource("mesh")
color = Color(0.3, 0.3, 0.32, 1)
max_stack = 1
tags = Array[StringName]([&"weapon", &"melee"])
components = Array[ExtResource("2_comp")]([SubResource("weapon")])
```

## 8. Effet (statut)

Fichier : `survival/effects/defs/<id>.tres`, registre `EFFECTS`. Appliqué par un événement
(`ApplyEffectAction`, section 9), un réglage (`sun_glare_effect`…) ou du code
(`SurvivalGame.apply_effect(pair, id, piles)`). `duration` 0 = jusqu'au retrait. Le `name` s'affiche
dans le HUD (un effet sans nom reste invisible). Comportement scripté facultatif : `behavior` = un
script `extends EffectBehavior` (`on_apply`, `tick`, `on_remove`, hôte seulement).

```tres
[gd_resource type="Resource" script_class="StatusEffect" format=3]

[ext_resource type="Script" path="res://survival/effects/status_effect.gd" id="1_effect"]
[ext_resource type="Script" path="res://survival/effects/stat_modifier.gd" id="2_mod"]

[sub_resource type="Resource" id="m1"]
script = ExtResource("2_mod")
stat = &"vision_dark"
op = 0
value = 0.3

[sub_resource type="Resource" id="m2"]
script = ExtResource("2_mod")
stat = &"hearing_muffle"
op = 0
value = 0.4

[resource]
script = ExtResource("1_effect")
id = &"effroi"
name = "Effroi"
description = "Le sang bat aux tempes, la vue se rétrécit."
duration = 20.0
stack_mode = 0
max_stacks = 1
modifiers = Array[ExtResource("2_mod")]([SubResource("m1"), SubResource("m2")])
ramp_in = 1.0
ramp_out = 6.0
tags = Array[StringName]([&"peur", &"vue"])
```
Comportement (ex. `survival/effects/behaviors/saignement.gd`, référencé par `behavior = ExtResource(...)`) :
```gdscript
extends EffectBehavior
## Exemple : perd 0,5 PV par seconde et par pile tant que l'effet dure.


func tick(stats: SurvivorStats, instance: EffectInstance, dt: float) -> void:
	stats.add_health(-0.5 * instance.stacks * instance.weight() * dt)
```

## 9. Événement du directeur (+ condition, action)

Fichier : `survival/director/defs/<id>.tres`, registre `EVENTS`. Quand : `min_day`/`max_day`,
`allow_day`/`allow_night`, `cooldown` (s), `max_per_night`, `conditions` ; fréquence : `weight`
(+ `weight_per_day`) ; intensité : `cost` (budget qui croît chaque jour) ; `target` : `0` = groupe,
`1` = un joueur qui remplit les conditions.

Conditions livrées (`survival/director/conditions/`) : `player_isolated.gd` (`distance`, `in_house`,
`solo_counts`), `is_night.gd`, `day_at_least.gd`, `weather_is.gd` (`presets`), `player_has_effect.gd`
(`effect` : id ou tag), `player_sheltered.gd` (`min_level`). Chacune : `required` (sinon simple bonus
`weight_mul`), `negate`.
Actions livrées (`survival/director/actions/`) : `spawn_proc_monster.gd` (`distance`, `count`,
`gene_min`, `gene_max`), `spawn_monster_def.gd` (`def`, `distance`), `set_weather.gd` (`preset`,
`transition`, `duration`), `play_sound_3d.gd`, `apply_effect.gd` (`effect_id`, `stacks`, `everyone`).

Exemple : à partir du jour 3, la nuit, un joueur déjà ivre se met à entendre siffler (acouphène).
```tres
[gd_resource type="Resource" script_class="DirectorEvent" format=3]

[ext_resource type="Script" path="res://survival/director/director_event.gd" id="1_event"]
[ext_resource type="Script" path="res://survival/director/event_condition.gd" id="2_cond"]
[ext_resource type="Script" path="res://survival/director/event_action.gd" id="3_action"]
[ext_resource type="Script" path="res://survival/director/conditions/player_has_effect.gd" id="4_has"]
[ext_resource type="Script" path="res://survival/director/actions/apply_effect.gd" id="5_apply"]

[sub_resource type="Resource" id="ivre"]
script = ExtResource("4_has")
effect = &"ivresse"

[sub_resource type="Resource" id="siffle"]
script = ExtResource("5_apply")
effect_id = &"acouphene"
stacks = 1

[resource]
script = ExtResource("1_event")
id = &"delire"
name = "Délire"
weight = 1.0
weight_per_day = 0.2
min_day = 3
cooldown = 240.0
max_per_night = 2
cost = 1.0
target = 1
conditions = Array[ExtResource("2_cond")]([SubResource("ivre")])
actions = Array[ExtResource("3_action")]([SubResource("siffle")])
```
Nouvelle condition : `survival/director/conditions/<nom>.gd` (puis `script = ExtResource(...)` dans
un `sub_resource`, comme `player_has_effect.gd` ci-dessus). `ctx` (`DirectorContext`) donne `day`,
`sun_up`, `players`, `houses`, `levels`, `effects`, `weather`, `group_distance(p)`…
```gdscript
class_name PlayerWoundedCondition
extends EventCondition
## Exemple : le joueur visé a moins de `health_below` PV.

@export var health_below: float = 30.0


func test(_ctx: DirectorContext, who: Node3D) -> bool:
	var s: SurvivorStats = SurvivorStats.of(who)
	return s != null and s.health < health_below
```
Nouvelle action : `survival/director/actions/<nom>.gd` ; elle agit par `ctx.director`
(`spawn_proc`, `spawn_def`, `set_weather`, `play_sound`, `apply_effect` : le réseau est géré).
```gdscript
class_name ScareEveryoneAction
extends EventAction
## Exemple : applique un effet à tous les joueurs vivants sauf le joueur visé.

@export var effect_id: StringName = &"acouphene"


func run(ctx: DirectorContext, who: Node3D) -> void:
	for p: Node3D in ctx.players:
		if p != who:
			ctx.director.apply_effect(p, effect_id, 1)
```

## 10. Critère de maison sûre

Paramètres : `survival/shelter/defs/<id>.tres`, registre `CRITERIA` (tous doivent passer pour
qu'une maison soit sûre ; `reason` s'affiche quand il échoue : « Maison peu sûre (2/3) : … »).
Un critère existant avec d'autres réglages suffit souvent — ex. toit sans aucune fuite :
```tres
[gd_resource type="Resource" script_class="RoofIntactCriterion" format=3]

[ext_resource type="Script" path="res://survival/shelter/criteria/toit_intact.gd" id="1_crit"]

[resource]
script = ExtResource("1_crit")
id = &"toit_etanche"
name = "Toit étanche"
reason = "le toit fuit"
allow_leaks = false
max_holes = 0
```
Nouvelle règle : `survival/shelter/criteria/<nom>.gd` (`extends ShelterCriterion`, surcharger
`passes(maison)`), qui ne lit que ce que la maison publie (`house.plan`, `house.ctx.data(...)`) :
l'évaluation doit rester une fonction de la graine. Puis un `.tres` comme ci-dessus qui la référence.
```gdscript
class_name HasUpstairsCriterion
extends ShelterCriterion
## Exemple : la maison a au moins `min_levels` niveaux (un étage où se replier).

@export var min_levels: int = 2


func passes(house: ProceduralHouse) -> bool:
	return house.plan != null and house.plan.levels.size() >= min_levels
```

## 11. Table de butin

Fichier : `survival/loot/defs/<id>.tres`, registre `LOOT`. `room_types` : pièces servies (liste
plus haut ; vide = toutes les pièces qu'aucune autre table ne sert) ; `surfaces` : `&"floor"` /
`&"furniture"` (vide = les deux) ; `fill_chance` : chance qu'un emplacement reçoive un objet ;
`entries` : objets, poids, quantités. Le butin est fixé par la graine (même graine = même butin).
Pour qu'un nouvel objet apparaisse, ajouter une entrée dans une table existante ou en créer une.

```tres
[gd_resource type="Resource" script_class="LootTable" format=3]

[ext_resource type="Script" path="res://survival/loot/loot_table.gd" id="1_table"]
[ext_resource type="Script" path="res://survival/loot/loot_entry.gd" id="2_entry"]
[ext_resource type="Resource" path="res://survival/items/defs/meds/vaccin_digestif.tres" id="3_vaccin"]
[ext_resource type="Resource" path="res://survival/items/defs/pills/pilule_bleue.tres" id="4_pilule"]

[sub_resource type="Resource" id="e1"]
script = ExtResource("2_entry")
item = ExtResource("3_vaccin")
weight = 1.0
min_count = 1
max_count = 1

[sub_resource type="Resource" id="e2"]
script = ExtResource("2_entry")
item = ExtResource("4_pilule")
weight = 2.0
min_count = 1
max_count = 3

[resource]
script = ExtResource("1_table")
id = &"salle_de_bain"
room_types = Array[int]([5])
fill_chance = 0.5
entries = Array[ExtResource("2_entry")]([SubResource("e1"), SubResource("e2")])
```
Ligne : `preload("res://survival/loot/defs/salle_de_bain.tres"),` dans `LOOT`.

---

## Interface (pour mémoire)

- HUD : `survival/ui/` (style commun `hud_style.gd`) — barre rapide `hotbar.gd`, état
  `status_hud.gd`, jour/heure/abri `cycle_hud.gd`, messages `notifications.gd`, inventaire
  `inventory_screen.gd` (détail : `item_details.gd`), fin de partie `end_screen.gd`.
- Message court au joueur : `SurvivalItems.tell(pair, "texte")` (hôte) ou `items.message.emit(...)`.
- Durées, opacités et seuils du HUD : groupe « Interface » de `survival/data/tuning.tres`.
