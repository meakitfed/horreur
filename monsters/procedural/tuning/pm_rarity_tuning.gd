class_name PMRarityTuning
extends Resource
## Barème de rareté (phase 2) : la rareté ne récompense plus l'aberration seule.
## Score = aberration × aberration_weight + archétype rare + combos émergents + spécimen extrême.
## Valeurs dans tuning/pm_rarity_tuning.tres ; la logique est dans genome/pm_rarity.gd (PMRarity).

## Poids des anciens points d'aberration (têtes, yeux, membres...).
@export var aberration_weight: float = 0.5
## Points pour un archétype rare : × (1 - poids / poids max).
@export var archetype_points: float = 1.5
## Points par combo émergent (les combos signature de l'archétype ne comptent pas).
@export var combo_points: float = 0.6
## Points par gène de forme / membres / tête tiré tout au bord de la plage de l'archétype.
@export var extreme_points: float = 0.4
## Marge (0..1 de la plage) sous laquelle un gène est « au bord ».
@export var extreme_margin: float = 0.05
## Plage minimale (0..1) pour qu'un gène borné compte comme extrême.
@export var extreme_min_width: float = 0.1
## Seuils des rangs (Peu commun, Rare, Aberrant, Abomination).
@export var tier_limits: PackedFloat32Array = PackedFloat32Array([1.5, 2.6, 3.6, 4.8])
