class_name HouseEvent
extends Archetype
## Événement de l'histoire d'une maison (abandonnée, pillée, inondée...), tiré une fois par
## maison. Ses effets sont des modificateurs lus par toutes les features (HouseHistory).

## Chance que l'événement ait eu lieu (si ses conditions sont remplies).
@export_range(0.0, 1.0) var chance: float = 0.5
## Conditions sur le plan : « basement », « upper », « single » (plain-pied).
@export var requires: PackedStringArray = PackedStringArray()
## Événements incompatibles (ids) : non tiré si l'un d'eux a eu lieu.
@export var excludes: Array[StringName] = []
## Années d'abandon ajoutées (min, max).
@export var years: Vector2 = Vector2.ZERO
## Modificateurs multiplicatifs (clé -> facteur), ex. {"furniture_keep": 0.6, "topple": 1.8}.
## Clés connues : furniture_keep, topple, grime, damage, boarded, wet, light_working, decor_keep.
## Une feature peut lire toute autre clé : HouseHistory.mod(clé).
@export var modifiers: Dictionary = {}
## Valeurs tirées (clé -> Vector2 min, max), ex. {"flood_level": Vector2(0.1, 0.5)}.
@export var values: Dictionary = {}


func applies_to(plan: HousePlan) -> bool:
	for r: String in requires:
		match r:
			"basement":
				if plan.basement == HousePlan.Basement.NONE:
					return false
			"upper":
				if plan.uppers == 0:
					return false
			"single":
				if plan.levels.size() > 1:
					return false
	return true
