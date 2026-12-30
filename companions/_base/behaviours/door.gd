extends Behaviour
## Une porte fermée le sépare de son maître : il gratte et gémit.

var _scratch: float = 0.0


func score() -> float:
	var leader: Node3D = mind.leader()
	return 1.0 if body.blocked_by_door() and leader != null and mind.distance_to(leader) > 2.0 else 0.0


func enter() -> void:
	body.halt()
	_scratch = 0.0


func tick(delta: float) -> bool:
	if not body.blocked_by_door():
		return false
	var at: Vector3 = body.mover.door.global_position
	body.face(at)
	gaze = at + Vector3.UP
	_scratch -= delta
	if _scratch <= 0.0:
		_scratch = body.play(&"dig") + mind.rng.randf_range(1.0, 3.0)
	whine(delta, 3.0, 6.0)
	return true
