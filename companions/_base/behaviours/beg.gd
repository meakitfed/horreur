extends Behaviour
## Quelqu'un a de la nourriture en main : il s'approche, s'assoit et mendie. params : range (m), stop (m).

var _who: PeopleSense.Person


func score() -> float:
	if mind.threats.level() > 1 or mind.hurt_time > 0.0:
		return 0.0
	var who: PeopleSense.Person = _holder()
	if who == null:
		return 0.0
	if active:
		return 1.0
	return clampf(mind.needs.get_need(&"hunger") * 1.1 + mind.personality.get_trait(&"greedy") * 0.6 - 0.35, 0.0, 1.4)


func enter() -> void:
	_who = _holder()


func tick(delta: float) -> bool:
	if _who == null or not is_instance_valid(_who.node):
		return false
	gaze = _who.node.global_position + Vector3.UP * 1.1
	# Un chien méfiant mendie de loin.
	var stop: float = maxf(pf(&"stop", 1.3), mind.people.comfort(_who) * 1.1)
	if travel(_who.node.global_position, &"trot" if _who.distance > stop + 2.0 else &"walk", stop, delta):
		body.face(_who.node.global_position)
		body.pose(&"sit" if mind.bonds.level(_who.peer).allows_petting else &"")
		whine(delta, 4.0, 10.0)
	return true


func exit() -> void:
	body.pose(&"")


func _holder() -> PeopleSense.Person:
	var best: PeopleSense.Person = null
	for q: PeopleSense.Person in mind.people.all():
		if q.distance < pf(&"range", 9.0) and mind.bonds.level_index(q.peer) > 0 and mind.holds_food(q.peer) \
				and (best == null or q.distance < best.distance):
			best = q
	return best
