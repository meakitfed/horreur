class_name HouseHistory
extends RefCounted
## Histoire tirée une fois pour une maison : événements (HouseEvent), années d'abandon,
## délabrement et richesse, modificateurs agrégés. Lue par toutes les features pour la cohérence
## (une maison pillée a moins de meubles et plus de chaises renversées, une maison inondée a un
## sous-sol trempé...).

var events: Array[StringName] = []
var years_abandoned: float = 0.0
## 0 neuf .. 1 ruine : délabrement du style aggravé par les années.
var decay: float = 0.0
## 0 pauvre .. 1 riche.
var wealth: float = 0.0
var _mods: Dictionary = {}
var _values: Dictionary = {}

## Années pour passer d'un délabrement nul à complet par le seul abandon.
const YEARS_TO_RUIN := 90.0


static func roll(plan: HousePlan, style: HouseStyle, rng: RandomNumberGenerator) -> HouseHistory:
	var h := HouseHistory.new()
	h.wealth = rng.randf_range(style.wealth.x, style.wealth.y)
	var base_decay: float = rng.randf_range(style.decay.x, style.decay.y)
	for ev: HouseEvent in HouseArchetypes.events():
		# Un tirage par événement, toujours consommé (ordre stable).
		var r: float = rng.randf()
		if r >= ev.chance or not ev.applies_to(plan):
			continue
		var blocked: bool = false
		for other: StringName in ev.excludes:
			if h.events.has(other):
				blocked = true
		if blocked:
			continue
		h.events.append(ev.id)
		h.years_abandoned += rng.randf_range(ev.years.x, ev.years.y)
		for k: Variant in ev.modifiers.keys():
			var key := StringName(str(k))
			h._mods[key] = float(h._mods.get(key, 1.0)) * float(ev.modifiers[k])
		for k: Variant in ev.values.keys():
			var range_v: Vector2 = ev.values[k]
			h._values[StringName(str(k))] = rng.randf_range(range_v.x, range_v.y)
	h.decay = clampf(base_decay + h.years_abandoned / YEARS_TO_RUIN, 0.0, 1.0)
	return h


func has(event_id: StringName) -> bool:
	return events.has(event_id)


## Produit des modificateurs de la clé (1 si aucun événement ne la touche).
func mod(key: StringName, default: float = 1.0) -> float:
	return _mods.get(key, default)


## Valeur tirée par un événement (default si aucun).
func value(key: StringName, default: float = 0.0) -> float:
	return _values.get(key, default)


func describe() -> String:
	return "%s, %.0f ans, délabrement %.2f, richesse %.2f" % [", ".join(events), years_abandoned, decay, wealth]
