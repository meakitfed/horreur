extends Behaviour
## Mort, pour de bon. Le corps reste. Tombé d'un coup, il s'effondre ; déjà à terre, il ne bouge plus.


func score() -> float:
	return 1.0 if mind.dead else 0.0


func enter() -> void:
	body.halt()
	body.hush()
	var lying: bool = mind.tuning.level(body.animator.get_pose()) >= 3
	body.pose(&"dead")
	if not lying:
		body.play(&"die")


func tick(_delta: float) -> bool:
	return true
