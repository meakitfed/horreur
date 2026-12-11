class_name DecorStory
extends Archetype
## « Histoire » d'une pièce, tirée une fois par pièce, cohérente avec l'histoire de la maison :
## pièce fouillée, départ précipité, chambre d'enfant, pièce condamnée... Elle module les couches
## du décor (multipliers), l'état des tableaux (painting_states) et ajoute ses propres objets (rules).
## Ajouter : un .tres dans archetypes/decor/stories/ + son chemin dans DecorRegistry.STORIES.

## Pièces du catalogue acceptées (vide = toutes) et refusées.
@export var rooms: PackedStringArray = PackedStringArray()
@export var excluded_rooms: PackedStringArray = PackedStringArray()
## Événements de la maison exigés (HouseHistory.events).
@export var requires_events: PackedStringArray = PackedStringArray()
## Poids multiplié par événement présent : {"looted": 6.0}.
@export var event_weights: Dictionary = {}
## Délabrement minimal de la maison.
@export var min_decay: float = 0.0
## Nombre maximal de pièces de la maison avec cette histoire (0 = illimité).
@export var max_per_house: int = 0
## Multiplicateurs par couche : surface, floor, wall, painting, rug, curtain, curtain_closed,
## cobweb, dust, topple, debris.
@export var multipliers: Dictionary = {}
## Poids des états des tableaux multipliés : straight, tilted, leaning, fallen, broken, missing.
@export var painting_states: Dictionary = {}
## Genres de tableaux préférés (remplace ceux de la pièce si non vide).
@export var painting_art: PackedStringArray = PackedStringArray()
@export var rules: Array[DecorRule] = []


func accepts(catalog_room: StringName, history: HouseHistory) -> bool:
	var r: String = String(catalog_room)
	if not rooms.is_empty() and not rooms.has(r):
		return false
	if excluded_rooms.has(r):
		return false
	for ev: String in requires_events:
		if not history.has(StringName(ev)):
			return false
	return history.decay >= min_decay


## Poids dans cette maison (événements).
func weight_in(history: HouseHistory) -> float:
	var w: float = weight
	for k: Variant in event_weights.keys():
		if history.has(StringName(str(k))):
			w *= float(event_weights[k])
	return w


func mult(key: StringName) -> float:
	return float(multipliers.get(String(key), multipliers.get(key, 1.0)))
