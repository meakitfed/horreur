class_name UndergroundEntranceTypes
extends RefCounted
## Registre des archétypes d'entrée de mine. Ajouter une entrée = un .tres UndergroundEntranceType
## dans entrances/ + une ligne ici (+ une ligne dans docs/CATALOGUE.md, section 6).

const LIST: Array[UndergroundEntranceType] = [
	preload("res://procgen/underground/entrances/galerie_paroi.tres"),
	preload("res://procgen/underground/entrances/puits_echelle.tres"),
]


static func by_id(id: StringName) -> UndergroundEntranceType:
	for t: UndergroundEntranceType in LIST:
		if t.id == id:
			return t
	return null


## Archétypes d'un genre.
static func of_kind(kind: UndergroundEntranceType.Kind) -> Array[UndergroundEntranceType]:
	var out: Array[UndergroundEntranceType] = []
	for t: UndergroundEntranceType in LIST:
		if t.kind == kind:
			out.append(t)
	return out
