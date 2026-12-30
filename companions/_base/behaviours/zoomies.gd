extends Behaviour
## Folie : il galope en rond. params : radius (m), laps (Vector2).

var _center := Vector3.ZERO
var _angle: float = 0.0
var _left: float = 0.0
var _way: float = 1.0


func score() -> float:
	return 1.0 if active else urge()


func enter() -> void:
	var leader: Node3D = mind.leader()
	_center = leader.global_position if leader != null and mind.near_leader(8.0) else mind.position()
	var out: Vector3 = mind.position() - _center
	_angle = atan2(out.z, out.x)
	_left = span(&"laps", Vector2(1.5, 3.0)) * TAU
	_way = 1.0 if mind.rng.randf() < 0.5 else -1.0


func tick(delta: float) -> bool:
	var radius: float = pf(&"radius", 3.5)
	# Le point tourne à la vitesse du galop ; il lui court après.
	var step: float = 4.5 / radius * delta
	var spot: Vector3 = _center + Vector3(cos(_angle), 0.0, sin(_angle)) * radius
	if flat(spot) < 2.5:
		_angle += step * _way
		_left -= step
	body.go_to(spot, &"run", 0.3)
	return _left > 0.0
