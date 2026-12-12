class_name ConsumeContext
extends RefCounted
## Contexte d'ingestion passé à ItemComponent.on_consume (hôte). Les composants agissent sur le
## survivant uniquement par ces méthodes (stats et food typés Node : les scripts de composants sont
## préchargés par le registre, qu'ils ne doivent pas référencer).

## Pair du joueur qui consomme.
var peer: int = 1
## L'exemplaire consommé (count = 1, état propre : cuit, maladies...).
var stack: ItemStack
## SurvivorStats du joueur.
var stats: Node
## SurvivalFood (maladies, contamination).
var food: Node


func _init(p_peer: int = 1, p_stack: ItemStack = null, p_stats: Node = null, p_food: Node = null) -> void:
	peer = p_peer
	stack = p_stack
	stats = p_stats
	food = p_food


func add_satiety(delta: float) -> void:
	if stats != null:
		stats.call(&"add_satiety", delta)


func add_health(delta: float) -> void:
	if stats != null:
		stats.call(&"add_health", delta)


func apply_effect(effect: StatusEffect, count: int = 1) -> void:
	if stats != null and effect != null:
		stats.call(&"apply_effect", effect, count)


func remove_effects_tagged(tag: StringName) -> void:
	if stats != null:
		stats.call(&"remove_effects_tagged", tag)


## Expose le joueur à une maladie (id) : tirage de l'hôte, sauf immunité. Vrai s'il l'attrape.
func expose(disease_id: StringName) -> bool:
	return food != null and bool(food.call(&"contract", peer, disease_id))


## Guérit les maladies en cours que ces tags de remède soignent ; renvoie leur nombre.
func cure(tags: Array[StringName]) -> int:
	return int(food.call(&"cure_tagged", peer, tags)) if food != null else 0
