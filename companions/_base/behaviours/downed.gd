extends Behaviour
## Blessé grave : il gît et gémit, et suit des yeux qui s'approche. params : pose.

var _fall: float = 0.0


func score() -> float:
	return 1.0 if mind.downed > 0.0 else 0.0


func enter() -> void:
	body.halt()
	body.pose(p(&"pose", &"dead"))
	_fall = body.play(&"die")


func tick(delta: float) -> bool:
	_fall -= delta
	if _fall <= 0.0:
		whine(delta, 4.0, 9.0)
	return true


func exit() -> void:
	if not mind.dead:
		body.pose(&"")
