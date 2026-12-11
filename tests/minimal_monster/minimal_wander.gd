extends MonsterState
## État WANDER du monstre minimal : immobile, il guette (détection de l'état de base).


func enter() -> void:
	monster.stop()


func physics_update(_delta: float) -> void:
	check_detection()
