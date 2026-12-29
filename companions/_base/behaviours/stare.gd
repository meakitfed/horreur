extends Behaviour
## Se fige et fixe le noir, là où il n'y a rien. params : hold (Vector2), growl (chance), distance (m).

var _left: float = 0.0
var _growls: bool = false


func score() -> float:
	return 1.0 if active else urge()


func enter() -> void:
	_left = span(&"hold", Vector2(3.0, 7.0))
	_growls = mind.rng.randf() < pf(&"growl", 0.25)
	var dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, mind.rng.randf() * TAU)
	gaze = mind.position() + dir * pf(&"distance", 15.0) + Vector3.UP * 1.2
	body.halt()
	body.face(gaze)
	body.pose(&"alert")


func tick(delta: float) -> bool:
	_left -= delta
	if _growls and _left < 2.0 and mind.silent <= 0.0:
		_growls = false
		body.speak(&"growl")
	return _left > 0.0


func exit() -> void:
	body.pose(&"")
