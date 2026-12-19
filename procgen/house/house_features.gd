class_name HouseFeatures
extends RefCounted
## Liste ordonnée des features d'une maison. Ajouter une feature = créer
## features/<nom>/<nom>_feature.gd (extends HouseFeature) + 1 ligne ici, à sa place.
## Ordre : plan -> structure -> trappe vers la mine -> ouvertures -> dégâts -> géométrie -> éclairage -> mobilier
## -> décor -> emplacements de butin -> finalisation.

const ORDER: Array[Script] = [
	preload("res://procgen/house/features/plan/plan_feature.gd"),
	preload("res://procgen/house/features/structure/structure_feature.gd"),
	preload("res://procgen/house/features/mine_hatch/mine_hatch_feature.gd"),
	preload("res://procgen/house/features/openings/openings_feature.gd"),
	preload("res://procgen/house/features/damage/damage_feature.gd"),
	preload("res://procgen/house/features/geometry/geometry_feature.gd"),
	preload("res://procgen/house/features/lighting/lighting_feature.gd"),
	preload("res://procgen/house/features/furniture/furniture_feature.gd"),
	preload("res://procgen/house/features/decor/decor_feature.gd"),
	preload("res://procgen/house/features/loot_spots/loot_spots_feature.gd"),
	preload("res://procgen/house/features/finalize/finalize_feature.gd"),
]


static func create() -> Array[HouseFeature]:
	var out: Array[HouseFeature] = []
	for s: Script in ORDER:
		out.append(s.new() as HouseFeature)
	return out
