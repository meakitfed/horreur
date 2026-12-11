class_name PlacementRules
extends RefCounted
## Toutes les règles de placement connues (pour les tests et la découverte). Une règle se
## référence directement depuis un archétype .tres ; l'ajouter ici aussi (1 ligne).

const ALL: Array[Script] = [
	preload("res://core/rules/placement/against_wall.gd"),
	preload("res://core/rules/placement/in_corner.gd"),
	preload("res://core/rules/placement/center.gd"),
	preload("res://core/rules/placement/on_floor.gd"),
	preload("res://core/rules/placement/lying.gd"),
	preload("res://core/rules/placement/in_front_of.gd"),
	preload("res://core/rules/placement/around.gd"),
	preload("res://core/rules/placement/beside.gd"),
	preload("res://core/rules/placement/stacked.gd"),
	preload("res://core/rules/placement/on_surface.gd"),
	preload("res://core/rules/placement/wall_eye_level.gd"),
	preload("res://core/rules/placement/grouped.gd"),
]
