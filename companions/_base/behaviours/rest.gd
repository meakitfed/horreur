extends Behaviour
## Tranquille, il s'installe près de son maître : assis, couché, endormi. params : pose, hold (Vector2, s),
## near (m) ; conditions de Behaviour.urge() : calm, energy_max, sheltered.

var _left: float = 0.0
var _placed: bool = false


func score() -> float:
	if mind.threats.level() > 0 or mind.hurt_time > 0.0:
		return 0.0
	if active:
		var leader: Node3D = mind.leader()
		return 1.0 if leader == null or mind.near_leader(8.0) else 0.0
	return urge()


func enter() -> void:
	_left = span(&"hold", Vector2(10.0, 25.0))
	_placed = false


func tick(delta: float) -> bool:
	var leader: Node3D = mind.leader()
	if not _placed:
		_placed = leader == null or travel(leader.global_position, &"walk", pf(&"near", 2.5), delta)
		if not _placed:
			return true
		body.halt()
		body.pose(p(&"pose", &"sit"))
	_left -= delta
	return _left > 0.0


func exit() -> void:
	body.pose(&"")
