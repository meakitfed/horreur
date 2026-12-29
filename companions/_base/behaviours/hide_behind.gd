extends Behaviour
## Il a peur, mais son maître est là : il se cache derrière lui, à l'opposé du monstre. params : behind (m).


func score() -> float:
	if mind.threats.level() < 2 or mind.leader() == null or not mind.near_leader(14.0) or mind.holds_order():
		return 0.0
	return maxf(mind.threats.pressure() * 1.5 - mind.boldness(), 0.0)


func tick(delta: float) -> bool:
	var t: Threat = mind.threats.worst()
	var leader: Node3D = mind.leader()
	if t == null or leader == null:
		return false
	var at: Vector3 = t.node.global_position
	var spot: Vector3 = leader.global_position + flat_dir(at, leader.global_position) * pf(&"behind", 1.3)
	gaze = MonsterTargets.center_of(t.node)
	if travel(body.closest_point(spot), &"run" if flat(spot) > 4.0 else &"trot", 0.5, delta):
		body.face(at)
		whine(delta, 3.0, 7.0)
	return true
