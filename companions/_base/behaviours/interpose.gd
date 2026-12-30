extends Behaviour
## Il se place entre le monstre et celui qu'il aime, et montre les dents. params : ahead (m), range (m), grit (hardiesse exigée).


func score() -> float:
	var who: Node3D = _protected()
	if who == null or mind.order_forbids_defence():
		return 0.0
	return clampf(mind.boldness() * 1.5 - pf(&"grit", 0.35), 0.0, 0.9)


func tick(delta: float) -> bool:
	var t: Threat = mind.threats.worst()
	var who: Node3D = _protected()
	if t == null or who == null:
		return false
	var at: Vector3 = t.node.global_position
	var spot: Vector3 = who.global_position + flat_dir(who.global_position, at) * minf(pf(&"ahead", 1.8), t.gap() * 0.5)
	gaze = MonsterTargets.center_of(t.node)
	if travel(ground(spot), &"run" if flat(spot) > 2.5 else &"trot", 0.5, delta):
		body.face(at)
	return true


## Celui que le monstre vise, sinon son maître, s'il est aimé et proche.
func _protected() -> Node3D:
	var t: Threat = mind.threats.worst()
	if t == null or t.level < 3 or t.beaten:
		return null
	var who: Node3D = t.target if is_instance_valid(t.target) else mind.leader()
	if who == null or not mind.level_of(who).protects or mind.distance_to(who) > pf(&"range", 14.0):
		return null
	return who
