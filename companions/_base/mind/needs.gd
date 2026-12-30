class_name Needs
extends RefCounted
## Besoins du compagnon, de 0 à 1 (sens de chacun : voir NeedDef).

var _defs: Array[NeedDef] = []
var _values: Dictionary[StringName, float] = {}


func _init(def: CompanionDef) -> void:
	_defs = def.needs
	for need: NeedDef in _defs:
		_values[need.id] = need.start


## 0 si le besoin n'existe pas pour cette espèce.
func get_need(id: StringName) -> float:
	return _values.get(id, 0.0)


func add(id: StringName, value: float) -> void:
	if _values.has(id):
		_values[id] = clampf(_values[id] + value, 0.0, 1.0)


## Effets d'un soin rendu par BondBook.apply.
func apply_care(event: CareEvent, scale: float = 1.0) -> void:
	for id: StringName in event.needs:
		add(id, event.needs[id] * scale)


func tick(delta: float, resting: bool) -> void:
	for need: NeedDef in _defs:
		add(need.id, (need.rest_rate if resting else need.rate) * delta / 60.0)
