class_name TraitDef
extends Resource
## Un trait de personnalité, tiré entre min et max au début de la partie.

@export var id: StringName = &""
@export_range(0, 1) var min: float = 0.0
@export_range(0, 1) var max: float = 1.0
