class_name CompanionDef
extends Resource
## Une espèce de compagnon : tout ce qui la distingue, en données. Partagée, donc jamais d'état ici.

## Identifiant (snake_case, = nom du dossier).
@export var id: StringName = &""
@export var name: String = ""
## Scène dont la racine est un Companion.
@export var scene: PackedScene
## Noms tirés au début de la partie.
@export var names: PackedStringArray = []
## Mots qui le désignent, quel que soit son nom (« le chien »).
@export var call_words: PackedStringArray = []
## Ordres compris (OrderSet).
@export var order_set: OrderSet
@export var bond: BondTuning
@export var obedience: ObedienceTuning
## Paliers, du plus hostile au plus proche.
@export var levels: Array[BondLevel] = []
@export var cares: Array[CareEvent] = []
@export var needs: Array[NeedDef] = []
@export var traits: Array[TraitDef] = []
@export var behaviours: Array[BehaviourDef] = []
@export var order_rules: Array[OrderRule] = []
## Réglages du corps.
@export var tuning: CompanionTuning
## Réglages des interactions (caresser, nourrir, soigner…).
@export var interactions: CompanionCareTuning


func care(care_id: StringName) -> CareEvent:
	for event: CareEvent in cares:
		if event.id == care_id:
			return event
	return null


## Rang d'un palier, -1 s'il n'existe pas.
func level_index(level_id: StringName) -> int:
	for i: int in levels.size():
		if levels[i].id == level_id:
			return i
	return -1


func order_rule(order_id: StringName) -> OrderRule:
	for rule: OrderRule in order_rules:
		if rule.order == order_id:
			return rule
	return null


func behaviour(behaviour_id: StringName) -> BehaviourDef:
	for item: BehaviourDef in behaviours:
		if item.id == behaviour_id:
			return item
	return null
