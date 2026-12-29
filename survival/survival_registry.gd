class_name SurvivalRegistry
extends RefCounted
## Registre de la survie : listes de preload (1 fichier + 1 ligne). test_survival_registry échoue si un
## .tres d'un dossier defs/ n'est pas enregistré ici ou si un id est dupliqué.
## Toute nouvelle liste se déclare dans all_lists().

const TUNING: SurvivalTuning = preload("res://survival/data/tuning.tres")

const EFFECTS: Array[StatusEffect] = [
	preload("res://survival/effects/defs/ivresse.tres"),
	preload("res://survival/effects/defs/epuisement.tres"),
	preload("res://survival/effects/defs/acouphene.tres"),
	preload("res://survival/effects/defs/ebloui.tres"),
]

## Objets (items/defs/<catégorie>/<id>.tres).
const ITEMS: Array[ItemDef] = [
	preload("res://survival/items/defs/food/conserve.tres"),
	preload("res://survival/items/defs/food/viande_crue.tres"),
	preload("res://survival/items/defs/food/croquettes.tres"),
	preload("res://survival/items/defs/barricade/planches.tres"),
	preload("res://survival/items/defs/tools/rechaud.tres"),
	preload("res://survival/items/defs/meds/vaccin_digestif.tres"),
	preload("res://survival/items/defs/meds/bandage.tres"),
	preload("res://survival/items/defs/pills/pilule_rouge.tres"),
	preload("res://survival/items/defs/pills/pilule_bleue.tres"),
	preload("res://survival/items/defs/pills/pilule_jaune.tres"),
	preload("res://survival/items/defs/weapons/barre_de_fer.tres"),
	preload("res://survival/items/defs/weapons/couteau.tres"),
	preload("res://survival/items/defs/weapons/bouteille.tres"),
	preload("res://survival/items/defs/toys/balle.tres"),
]

## Maladies (diseases/defs/<id>.tres) : stades, cuisson, vaccin.
const DISEASES: Array[DiseaseDef] = [
	preload("res://survival/diseases/defs/salmonelle.tres"),
	preload("res://survival/diseases/defs/vers.tres"),
]

## Recettes objet <-> objet (recipes/defs/<id>.tres), essayées dans l'ordre.
const RECIPES: Array[ItemRecipe] = [
	preload("res://survival/recipes/defs/cuire.tres"),
]

## Tables de butin (loot/defs/<id>.tres) ; une table sans room_types sert les autres pièces.
const LOOT: Array[LootTable] = [
	preload("res://survival/loot/defs/cuisine.tres"),
	preload("res://survival/loot/defs/sejour.tres"),
	preload("res://survival/loot/defs/autre.tres"),
]

## Critères de maison sûre (shelter/defs/<id>.tres, script dans shelter/criteria/), tous évalués.
const CRITERIA: Array[ShelterCriterion] = [
	preload("res://survival/shelter/defs/porte_entree.tres"),
	preload("res://survival/shelter/defs/toit_intact.tres"),
	preload("res://survival/shelter/defs/rdc_ferme.tres"),
]

## Événements du directeur (director/defs/<id>.tres : conditions et actions inline).
const EVENTS: Array[DirectorEvent] = [
	preload("res://survival/director/defs/rodeur_isole.tres"),
	preload("res://survival/director/defs/orage.tres"),
	preload("res://survival/director/defs/bruit_porte.tres"),
	preload("res://survival/director/defs/vague.tres"),
]

static var _items_by_id: Dictionary[StringName, ItemDef] = {}


static func tuning() -> SurvivalTuning:
	return TUNING


static func effect(id: StringName) -> StatusEffect:
	for e: StatusEffect in EFFECTS:
		if e.id == id:
			return e
	return null


static func disease(id: StringName) -> DiseaseDef:
	for d: DiseaseDef in DISEASES:
		if d.id == id:
			return d
	return null


static func event(id: StringName) -> DirectorEvent:
	for e: DirectorEvent in EVENTS:
		if e.id == id:
			return e
	return null


static func item(id: StringName) -> ItemDef:
	if _items_by_id.is_empty():
		for d: ItemDef in ITEMS:
			_items_by_id[d.id] = d
	return _items_by_id.get(id)


## Table de butin d'un emplacement : la première qui sert ce type de pièce, sinon la première
## table par défaut qui sert cette surface (null : rien à poser).
static func loot_table_for(room_type: int, surface: StringName) -> LootTable:
	for t: LootTable in LOOT:
		if not t.is_default() and t.serves(room_type, surface):
			return t
	for t: LootTable in LOOT:
		if t.is_default() and t.serves(room_type, surface):
			return t
	return null


## Toutes les listes enregistrées, par nom (pour les tests : couverture des defs/, ids uniques).
static func all_lists() -> Dictionary[String, Array]:
	return {
		"EFFECTS": EFFECTS,
		"ITEMS": ITEMS,
		"LOOT": LOOT,
		"DISEASES": DISEASES,
		"RECIPES": RECIPES,
		"CRITERIA": CRITERIA,
		"EVENTS": EVENTS,
	}
