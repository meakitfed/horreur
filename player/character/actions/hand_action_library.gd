class_name HandActionLibrary
extends RefCounted
## Registre des actions (HandAction). Ajouter : actions/defs/<id>.tres + 1 ligne ici.

const DEFS: Array[HandAction] = [
	preload("res://player/character/actions/defs/door.tres"),
	preload("res://player/character/actions/defs/switch.tres"),
	preload("res://player/character/actions/defs/pickup.tres"),
	preload("res://player/character/actions/defs/wave.tres"),
	preload("res://player/character/actions/defs/strike.tres"),
	preload("res://player/character/actions/defs/stab.tres"),
	preload("res://player/character/actions/defs/throw.tres"),
	preload("res://player/character/actions/defs/eat.tres"),
	preload("res://player/character/actions/defs/pill.tres"),
	preload("res://player/character/actions/defs/inject.tres"),
	preload("res://player/character/actions/defs/cook.tres"),
	preload("res://player/character/actions/defs/barricade.tres"),
	preload("res://player/character/actions/defs/unbarricade.tres"),
	preload("res://player/character/actions/defs/pet.tres"),
	preload("res://player/character/actions/defs/offer.tres"),
]


static func of(id: StringName) -> HandAction:
	for d: HandAction in DEFS:
		if d.id == id:
			return d
	return null


static func has(id: StringName) -> bool:
	return of(id) != null
