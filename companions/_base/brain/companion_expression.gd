class_name CompanionExpression
extends RefCounted
## Ce que son corps dit en permanence, quoi qu'il fasse : queue, oreilles, tension et regard, d'après sa peur, la
## menace sentie, son contentement et qui lui parle. Seul à appeler set_mood et look_at_point.

const HEAD := 1.5

var _mind: CompanionMind


func _init(mind: CompanionMind) -> void:
	_mind = mind


func tick(current: Behaviour) -> void:
	if _mind.dead:
		_mind.companion.body.look_clear()
		return
	_mood(current)
	_look(current)


func _mood(current: Behaviour) -> void:
	var fear: float = _mind.needs.get_need(&"fear")
	var level: int = _mind.threats.level()
	var tail: StringName = &"still"
	var ears: float = 0.1
	var tension: float = maxf(fear - 0.35, 0.0)
	if level > 0:
		tail = &"high" if level > 1 else &"still"
		ears = 1.0
		tension = maxf(tension, _mind.threats.pressure())
		if fear > 0.55 and _mind.boldness() < 0.5:
			tail = &"tucked"
			ears = -1.0
	elif fear > 0.6 or _mind.hurt_time > 0.0:
		tail = &"tucked"
		ears = -0.8
	elif _mind.pleased > 0.0:
		tail = &"wag_fast"
		ears = 0.3
	elif _mind.near_leader(8.0) and _mind.needs.get_need(&"attention") < 0.75:
		tail = &"wag"
	elif fear > 0.35 or _mind.masters.mourned != 0 or _mind.needs.get_need(&"energy") < 0.25:
		tail = &"low"
		ears = -0.3
	if _mind.silent > 0.0 and level > 1:
		tension = minf(tension + 0.2, 1.0)  # Se taire lui coûte.
	if current != null:
		tail = current.p(&"tail", tail)
		ears = current.pf(&"ears", ears)
		tension = maxf(tension, current.pf(&"tension", 0.0))
	_mind.companion.body.set_mood(tail, ears, tension)


## Le comportement d'abord ; puis la menace ; puis qui lui parle ; puis son maître, de temps en temps.
func _look(current: Behaviour) -> void:
	var body: CompanionBody = _mind.companion.body
	if _mind.glance > 0.0 and _mind.watched() != null:
		body.look_at_point(_mind.watched().global_position + Vector3.UP * HEAD, 1.0)
		return
	if current != null and current.gaze.is_finite():
		body.look_at_point(current.gaze, 1.0)
		return
	var threat: Threat = _mind.threats.worst()
	if threat != null:
		body.look_at_point(MonsterTargets.center_of(threat.node), 1.0)
		return
	var who: Node3D = _mind.watched()
	if who != null:
		body.look_at_point(who.global_position + Vector3.UP * HEAD, 1.0)
		return
	var near: PeopleSense.Person = _mind.people.nearest(7.0)
	if near != null and near.visible and fmod(Time.get_ticks_msec() / 1000.0, 9.0) < 4.0:
		body.look_at_point(near.node.global_position + Vector3.UP * HEAD, 0.7)
	else:
		body.look_clear()
