class_name DamageArchetype
extends Archetype
## Un type de dégâts (archétype .tres dans archetypes/damage/, enregistré par une ligne dans
## DamageRegistry.ARCHETYPES) : une implémentation (script DamageKind de features/damage/kinds/)
## et ses réglages. Plusieurs archétypes peuvent partager une implémentation avec des réglages
## différents (brèche à mi-hauteur / cloison effondrée, trou ouvert / planches manquantes...).
##
## Tirage : poids (Archetype.weight) × (0,5 + délabrement) × boosts des événements de l'histoire,
## nul sous min_decay. Causes : « age » = tiré au hasard dans la maison selon l'état ;
## « water » = tiré en cascade sous une arrivée d'eau (trou du toit -> plancher pourri...).
## Réglages propres à une implémentation : params « damage/<nom> » (voir chaque kind).

enum Target { WALL, FLOOR, CEILING, ROOF }

## Script de l'implémentation (extends DamageKind).
@export var implementation: Script
@export var target: Target = Target.WALL
## « age » (tirage libre) et / ou « water » (cascade sous une fuite).
@export var causes: PackedStringArray = PackedStringArray(["age"])
## Délabrement minimal de la maison (HouseHistory.decay) pour être tiré.
@export_range(0.0, 1.0) var min_decay: float = 0.0
## Nombre maximal par maison.
@export var max_count: int = 2
## Niveaux permis : « basement », « ground », « upper » (vide = tous).
@export var levels: PackedStringArray = PackedStringArray()
## Taille (m) : x = largeur (le long du mur / x du plan / le long du faîtage), y = hauteur
## (mur) ou profondeur (z du plan / vers l'égout). Tirée entre size_min et size_max.
@export var size_min: Vector2 = Vector2(0.5, 0.5)
@export var size_max: Vector2 = Vector2(1.0, 1.0)
## Facteur de poids par événement de l'histoire (id -> facteur), ex. {"flooded": 2.0}.
@export var event_boost: Dictionary = {}
## Étiquettes du catalogue (catégorie damage) du matériau mis à nu (au moins une), ex. « damage:lath ».
@export var materials: PackedStringArray = PackedStringArray()


func has_cause(c: String) -> bool:
	return causes.has(c)


func allows_level(kind: int) -> bool:
	if levels.is_empty():
		return true
	return levels.has(["basement", "ground", "upper"][kind])


## Poids de tirage pour une maison (0 = jamais).
func weight_for(history: HouseHistory) -> float:
	if history.decay < min_decay:
		return 0.0
	var w: float = weight * (0.5 + history.decay)
	for ev: StringName in history.events:
		w *= float(event_boost.get(String(ev), 1.0))
	return w


func size(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(rng.randf_range(size_min.x, size_max.x), rng.randf_range(size_min.y, size_max.y))
