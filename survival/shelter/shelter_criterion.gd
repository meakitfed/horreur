class_name ShelterCriterion
extends Resource
## Critère de maison sûre (script : shelter/criteria/<nom>.gd, paramètres : shelter/defs/<id>.tres,
## 1 ligne dans SurvivalRegistry.CRITERIA). Ne lit que ce que la maison publie (plan, ctx.data) :
## l'évaluation est une fonction pure de la graine, identique chez tous les joueurs.

@export var id: StringName = &""
## Nom court du critère (« Porte d'entrée »).
@export var name: String = ""
## Raison affichée quand le critère échoue (« porte d'entrée absente »).
@export var reason: String = ""


## Vrai si la maison satisfait le critère (à surcharger).
func passes(_house: ProceduralHouse) -> bool:
	return true


## {ok: bool, reason: String} (reason vide si ok).
func evaluate(house: ProceduralHouse) -> Dictionary:
	var ok: bool = house != null and house.ctx != null and passes(house)
	return {"ok": ok, "reason": "" if ok else reason}
