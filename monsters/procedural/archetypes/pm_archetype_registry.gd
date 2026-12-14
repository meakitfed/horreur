class_name PMArchetypeRegistry
extends RefCounted
## Liste des archétypes et choix déterministe par la graine.
## Ajouter un archétype = 1 fichier .tres dans archetypes/ + 1 ligne dans LIST.

## load() à l'initialisation de la classe, pas preload() : PMArchetype dépend de PMGenome, qui
## dépend de ce registre ; un preload ici formait un cycle à la compilation (.tres illisibles).
static var LIST: Array[PMArchetype] = [
	load("res://monsters/procedural/archetypes/grand_maigre.tres"),
	load("res://monsters/procedural/archetypes/ecorche.tres"),
	load("res://monsters/procedural/archetypes/mere_araignee.tres"),
	load("res://monsters/procedural/archetypes/noye.tres"),
	load("res://monsters/procedural/archetypes/rampant.tres"),
	load("res://monsters/procedural/archetypes/grappe.tres"),
	load("res://monsters/procedural/archetypes/ver_gueule.tres"),
	load("res://monsters/procedural/archetypes/pantin_cire.tres"),
]


## Archétype d'une graine : tirage pondéré par les poids, flux aléatoire à part (clé
## « pm_archetype ») pour que le choix ne dépende pas de l'ordre des gènes.
static func pick(seed_value: int) -> PMArchetype:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_archetype:%d" % seed_value)
	return pick_weighted(rng.randf())


## Archétype pour un tirage t (0..1) selon les poids.
static func pick_weighted(t: float) -> PMArchetype:
	var total: float = total_weight()
	var acc: float = 0.0
	for a: PMArchetype in LIST:
		acc += a.weight / total
		if t < acc:
			return a
	return LIST[LIST.size() - 1]


static func total_weight() -> float:
	var total: float = 0.0
	for a: PMArchetype in LIST:
		total += maxf(a.weight, 0.0)
	return total


## Archétype par identifiant (null si inconnu ou vide : génome « libre », sans archétype).
static func get_by_id(id: StringName) -> PMArchetype:
	if id == &"":
		return null
	for a: PMArchetype in LIST:
		if a.id == id:
			return a
	return null


## Poids le plus élevé (barème de rareté : un archétype rare vaut plus de points).
static func max_weight() -> float:
	var m: float = 0.0
	for a: PMArchetype in LIST:
		m = maxf(m, a.weight)
	return m
