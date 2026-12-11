class_name DecorLayer
extends RefCounted
## Une couche du décor d'une pièce (tableaux, textiles, objets, poussière, salissures), appelée
## dans l'ordre de DecorRegistry.LAYERS pendant plan() de la feature décor, pièce par pièce.
## Elle lit et remplit le DecorJob (aire de placement, objets déjà posés, sortie DecorPlan).
## Aléatoire : job.rng_for(id()) (propre à la couche et à la pièce : ajouter une couche ne
## change pas les autres). Ajouter une couche = 1 script ici (layers/) + 1 ligne dans LAYERS.


func id() -> StringName:
	return &"layer"


## Vrai si la couche s'applique aussi aux pièces sans RoomDecor (salissures, poussière).
func always() -> bool:
	return false


func plan_room(_job: DecorJob) -> void:
	pass
