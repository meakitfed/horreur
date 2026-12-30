class_name Personality
extends RefCounted
## Personnalité tirée une fois au début de la partie.

const NEUTRAL: float = 0.5

var _values: Dictionary[StringName, float] = {}


func roll(def: CompanionDef, rng: RandomNumberGenerator) -> void:
	_values.clear()
	for item: TraitDef in def.traits:
		_values[item.id] = rng.randf_range(item.min, item.max)


## 0..1 ; neutre si le trait n'a pas été tiré.
func get_trait(id: StringName) -> float:
	return _values.get(id, NEUTRAL)
