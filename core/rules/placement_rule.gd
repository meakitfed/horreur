class_name PlacementRule
extends Resource
## Règle de placement réutilisable : propose des poses candidates (Placement) dans une
## PlacementArea ; l'appelant valide chaque candidate (area.can_place) et garde la première
## acceptée. Une règle est sans état (partagée par toutes les maisons) : ce qu'elle doit retenir
## d'un essai à l'autre va dans `state`, un dictionnaire propre à un appel.
## Ajouter une règle = 1 script dans core/rules/placement/ qui étend PlacementRule (+ une ligne
## dans PlacementRules.ALL pour les tests), puis la référencer depuis un archétype .tres.

## Nombre maximal de candidates essayées.
@export var attempts: int = 24


## Candidate numéro attempt (0, 1, ...), ou null pour sauter cet essai. Pour abandonner tout de
## suite, mettre state["stop"] = true.
## size : taille locale de l'objet (x largeur, y hauteur, z profondeur), avant rotation.
## anchor : pose d'un objet de référence (meuble parent), ou null.
func candidate(_area: PlacementArea, _size: Vector3, _rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, _state: Dictionary) -> Placement:
	return null


## Essaie les candidates jusqu'à la première acceptée par l'aire ; null si aucune.
## La pose acceptée n'est PAS enregistrée : appeler area.commit().
func find(area: PlacementArea, size: Vector3, solid: bool, rng: RandomNumberGenerator,
		anchor: Placement = null, state: Dictionary = {}) -> Placement:
	for attempt: int in attempts:
		var p: Placement = candidate(area, size, rng, anchor, attempt, state)
		if state.get("stop", false):
			state.erase("stop")
			return null
		if p != null and area.can_place(p, size, solid):
			return p
	return null
