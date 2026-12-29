extends Node3D
## Joueur factice d'une saisie en réseau (test_companion_danger) : local chez son propriétaire, et figé ou non.

## Vrai quand la saisie lui a retiré le contrôle.
var frozen: bool:
	get:
		return not is_physics_processing()


func is_local_player() -> bool:
	return is_multiplayer_authority()


func _physics_process(_delta: float) -> void:
	pass
