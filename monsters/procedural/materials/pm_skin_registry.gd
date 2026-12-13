class_name PMSkinRegistry
extends RefCounted
## Liste des matières de peau (PMSkinPreset). Ajouter une matière = 1 fichier materials/<id>.tres
## + 1 ligne dans LIST (+ son id dans PMArchetype.SKIN_IDS pour qu'un archétype puisse la permettre).

const LIST: Array[PMSkinPreset] = [
	preload("res://monsters/procedural/materials/pale.tres"),
	preload("res://monsters/procedural/materials/raw.tres"),
	preload("res://monsters/procedural/materials/bark.tres"),
	preload("res://monsters/procedural/materials/mold.tres"),
	preload("res://monsters/procedural/materials/plastic.tres"),
	preload("res://monsters/procedural/materials/wax.tres"),
	preload("res://monsters/procedural/materials/ash.tres"),
	preload("res://monsters/procedural/materials/drowned.tres"),
]


## Matière par identifiant (null si inconnue).
static func get_by_id(id: StringName) -> PMSkinPreset:
	for s: PMSkinPreset in LIST:
		if s.id == id:
			return s
	return null


## Matière d'un indice PMGeneTable.SkinKind (= rang dans PMArchetype.SKIN_IDS).
## Repli : la première matière de la liste.
static func for_kind(kind: int) -> PMSkinPreset:
	if kind >= 0 and kind < PMArchetype.SKIN_IDS.size():
		var found: PMSkinPreset = get_by_id(StringName(PMArchetype.SKIN_IDS[kind]))
		if found != null:
			return found
	return LIST[0]
