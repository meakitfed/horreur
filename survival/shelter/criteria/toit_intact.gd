class_name RoofIntactCriterion
extends ShelterCriterion
## Toit sans trou : aucune zone à ciel ouvert (DamageData.sky) ; si allow_leaks est faux, aucune
## fuite non plus (tuiles manquantes).

@export var allow_leaks: bool = true
## Nombre de trous tolérés.
@export var max_holes: int = 0


func passes(house: ProceduralHouse) -> bool:
	var dmg: DamageData = house.ctx.data(&"damage") as DamageData
	if dmg == null:
		return true
	var holes: int = dmg.sky.size() + (0 if allow_leaks else dmg.leaks.size())
	return holes <= max_holes
