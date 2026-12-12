class_name DiseaseDef
extends Resource
## Maladie (diseases/defs/<id>.tres + 1 ligne SurvivalRegistry.DISEASES). Portée par un aliment
## (FoodComponent.diseases), attrapée à l'ingestion (infect_chance, RNG de l'hôte) sauf immunité :
## un effet actif portant le tag vaccine_tag (vaccin). Incubation sans symptôme, puis les stades
## dans l'ordre ; guérison naturelle après le dernier, ou par un remède (CureComponent) dont un tag
## est dans cured_by_tags.

@export var id: StringName = &""
@export var name: String = ""
@export_multiline var description: String = ""
## Probabilité d'attraper la maladie en mangeant un aliment qui la porte.
@export_range(0.0, 1.0) var infect_chance: float = 1.0
## Délai sans symptôme avant le premier stade (s).
@export var incubation: float = 60.0
@export var stages: Array[DiseaseStage] = []
## La cuisson (action de recette RemoveDiseases) retire cette maladie d'un aliment.
@export var removed_by_cooking: bool = true
## Tag d'immunité : un effet actif qui le porte (vaccin) empêche de l'attraper (vide = aucun vaccin).
@export var vaccine_tag: StringName = &""
## Tags de remède qui la guérissent (CureComponent.cures).
@export var cured_by_tags: Array[StringName] = []

const TAG := &"maladie"

var _effects: Dictionary[int, StatusEffect] = {}


## Durée totale (incubation + stades).
func total_duration() -> float:
	var t: float = incubation
	for s: DiseaseStage in stages:
		t += s.duration
	return t


## Stade au temps écoulé depuis la contamination : -1 = incubation, stages.size() = guérie.
func stage_at(elapsed: float) -> int:
	var t: float = incubation
	if elapsed < t:
		return -1
	for i: int in stages.size():
		t += stages[i].duration
		if elapsed < t:
			return i
	return stages.size()


## Effet appliqué pendant le stade i (construit une fois).
func stage_effect(i: int) -> StatusEffect:
	if i < 0 or i >= stages.size():
		return null
	if not _effects.has(i):
		var s: DiseaseStage = stages[i]
		var e := StatusEffect.new()
		e.id = StringName("%s/%d" % [id, i])
		e.name = s.name if s.name != "" else name
		e.modifiers = s.modifiers
		e.ramp_in = s.ramp_in
		e.ramp_out = s.ramp_out
		e.tint_color = s.tint_color
		e.tags = [TAG, id]
		_effects[i] = e
	return _effects[i]


func is_cured_by(tags: Array[StringName]) -> bool:
	for t: StringName in tags:
		if cured_by_tags.has(t):
			return true
	return false
