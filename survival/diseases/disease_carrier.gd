class_name DiseaseCarrier
extends RefCounted
## Maladies en cours d'un survivant (hôte) : temps écoulé de chacune, stade appliqué comme effet
## sur ses SurvivorStats. Une maladie déjà en cours ne se réattrape pas.

## id -> définition, temps écoulé depuis la contamination, stade appliqué (-1 = incubation).
var defs: Dictionary[StringName, DiseaseDef] = {}
var elapsed: Dictionary[StringName, float] = {}
var stage: Dictionary[StringName, int] = {}


func has(id: StringName) -> bool:
	return defs.has(id)


func ids() -> Array[StringName]:
	return defs.keys()


## Contamine (faux si déjà en cours).
func infect(def: DiseaseDef) -> bool:
	if def == null or defs.has(def.id):
		return false
	defs[def.id] = def
	elapsed[def.id] = 0.0
	stage[def.id] = -1
	return true


## Avance toutes les maladies de dt ; passe d'un stade à l'autre ; guérison après le dernier.
func tick(stats: SurvivorStats, dt: float) -> void:
	for id: StringName in defs.keys():
		elapsed[id] += dt
		var def: DiseaseDef = defs[id]
		var s: int = def.stage_at(elapsed[id])
		if s == stage[id]:
			continue
		_leave_stage(stats, def, stage[id])
		if s >= def.stages.size():
			_forget(id)
		else:
			stage[id] = s
			if s >= 0 and stats != null:
				stats.apply_effect(def.stage_effect(s))


## Guérit une maladie (symptômes retirés en douceur). Faux si elle n'était pas en cours.
func cure(stats: SurvivorStats, id: StringName) -> bool:
	if not defs.has(id):
		return false
	_leave_stage(stats, defs[id], stage[id])
	_forget(id)
	return true


func _leave_stage(stats: SurvivorStats, def: DiseaseDef, s: int) -> void:
	var e: StatusEffect = def.stage_effect(s)
	if e != null and stats != null:
		stats.remove_effect(e.id)


func _forget(id: StringName) -> void:
	defs.erase(id)
	elapsed.erase(id)
	stage.erase(id)
