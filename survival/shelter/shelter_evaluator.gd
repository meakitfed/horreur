class_name ShelterEvaluator
extends RefCounted
## Évalue les critères de maison sûre (SurvivalRegistry.CRITERIA) sur une maison. Le résultat ne
## dépend que de la graine (plan et données publiées par la maison) : mis en cache par graine.

var criteria: Array[ShelterCriterion] = []
var _cache: Dictionary[int, ShelterReport] = {}


func _init(p_criteria: Array[ShelterCriterion] = SurvivalRegistry.CRITERIA) -> void:
	criteria = p_criteria


## Rapport (mis en cache) d'une maison générée.
func report(house: ProceduralHouse) -> ShelterReport:
	if house == null:
		return null
	var r: ShelterReport = _cache.get(house.house_seed)
	if r == null:
		r = evaluate(house, criteria)
		_cache[house.house_seed] = r
	return r


func clear() -> void:
	_cache.clear()


## Évalue sans cache.
static func evaluate(house: ProceduralHouse, list: Array[ShelterCriterion] = SurvivalRegistry.CRITERIA) -> ShelterReport:
	var r := ShelterReport.new()
	r.house_seed = house.house_seed if house != null else 0
	r.total = list.size()
	for c: ShelterCriterion in list:
		var res: Dictionary = c.evaluate(house)
		if bool(res.get("ok", false)):
			r.passed.append(c.id)
		else:
			r.reasons.append(String(res.get("reason", c.name)))
	return r
