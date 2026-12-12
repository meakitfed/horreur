class_name ShelterReport
extends RefCounted
## Résultat de l'évaluation d'une maison : critères remplis, raisons des échecs.

var house_seed: int = 0
## Ids des critères remplis.
var passed: Array[StringName] = []
## Raisons des critères manqués (dans l'ordre du registre).
var reasons: PackedStringArray = []
var total: int = 0


func score() -> int:
	return passed.size()


## Maison sûre : tous les critères remplis.
func ok() -> bool:
	return passed.size() == total


func has(criterion_id: StringName) -> bool:
	return passed.has(criterion_id)


## « 2/3 »
func score_text() -> String:
	return "%d/%d" % [score(), total]


## « Maison sûre (3/3) » ou « Maison peu sûre (1/3) : toit troué, ... ».
func describe() -> String:
	if ok():
		return "Maison sûre (%s)" % score_text()
	return "Maison peu sûre (%s) : %s" % [score_text(), ", ".join(reasons)]
