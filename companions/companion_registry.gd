class_name CompanionRegistry
extends RefCounted
## Espèces de compagnons. En ajouter une = une ligne ici, vers sa CompanionDef.

const DEFS: Array[CompanionDef] = [
	preload("res://companions/dog/dog.tres"),
]


## null si l'espèce est inconnue.
static func find(id: StringName) -> CompanionDef:
	for def: CompanionDef in DEFS:
		if def.id == id:
			return def
	return null
