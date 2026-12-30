extends OrderBehaviour
## « Stop » : il lâche tout, s'arrête et regarde qui parle.

var _left: float = 0.0


func enter() -> void:
	_left = pf(&"wait", 2.0)
	body.halt()
	mind.drop_toy()


func tick(delta: float) -> bool:
	var who: Node3D = speaker()
	if who != null:
		gaze = who.global_position + Vector3.UP * CompanionExpression.HEAD
	mind.fulfil()
	_left -= delta
	return _left > 0.0
