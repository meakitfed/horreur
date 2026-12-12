class_name SurvivalRegistry
extends RefCounted
## Registre de la survie : listes de preload (1 fichier + 1 ligne). test_survival_registry échoue si un
## .tres d'un dossier defs/ n'est pas enregistré ici ou si un id est dupliqué.
## Les phases suivantes ajoutent ITEMS, DISEASES, RECIPES, EVENTS, CRITERIA, LOOT sur ce modèle
## (et les déclarent dans all_lists()).

const TUNING: SurvivalTuning = preload("res://survival/data/tuning.tres")

const EFFECTS: Array[StatusEffect] = [
	preload("res://survival/effects/defs/ivresse.tres"),
	preload("res://survival/effects/defs/epuisement.tres"),
	preload("res://survival/effects/defs/acouphene.tres"),
]


static func tuning() -> SurvivalTuning:
	return TUNING


static func effect(id: StringName) -> StatusEffect:
	for e: StatusEffect in EFFECTS:
		if e.id == id:
			return e
	return null


## Toutes les listes enregistrées, par nom (pour les tests : couverture des defs/, ids uniques).
static func all_lists() -> Dictionary[String, Array]:
	return {
		"EFFECTS": EFFECTS,
	}
