extends Behaviour
## Accueil d'un joueur aperçu (un fichier de réglages par palier). params : approach (m, distance où il
## s'arrête ; 0 : il ne vient pas), back_off (m, distance reprise), pace, pose, clips, hold (s), barks (Vector2).

var _who: Node3D
var _peer: int = 0
var _barks: int = 0
var _growl: bool = false
var _bark_in: float = 0.0
var _clips: Array = []
var _busy: float = 0.0
var _left: float = 0.0


func score() -> float:
	if active:
		return 1.0 if is_instance_valid(_who) else 0.0
	var s: PeopleSense.Sighting = mind.sighting
	return 1.0 if s != null and s.greeting == def.id and mind.hurt_time <= 0.0 else 0.0


func enter() -> void:
	var s: PeopleSense.Sighting = mind.sighting
	mind.sighting = null
	_who = s.node
	_peer = s.peer
	_growl = s.growl
	_barks = roundi(span(&"barks", Vector2(1.0, 3.0))) if s.bark else 0
	_bark_in = 0.0
	_clips = (p(&"clips", []) as Array).duplicate()
	_busy = 0.0
	_left = pf(&"hold", 3.0)


func tick(delta: float) -> bool:
	if not is_instance_valid(_who) or not _who.is_inside_tree():
		return false
	var at: Vector3 = _who.global_position
	gaze = at + Vector3.UP * CompanionExpression.HEAD
	_speak(delta)
	_busy -= delta
	if _busy > 0.0:
		return true
	var approach: float = pf(&"approach", 0.0)
	var back: float = pf(&"back_off", 0.0)
	if approach > 0.0 and not travel(at, p(&"pace", &"trot"), approach, delta):
		return true
	if back > 0.0 and flat(at) < back:
		if body.arrived():
			var away: Vector3 = away_from(at, 4.0)
			if not away.is_finite():
				return true
			body.go_to(away, &"trot", 0.5)
	else:
		body.halt()
		body.face(at)
		if def.params.has(&"pose"):
			body.pose(p(&"pose", &""))
		if not _clips.is_empty():
			_busy = body.play(_clips.pop_front() as StringName)
			return true
	_left -= delta
	return _left > 0.0 or _barks > 0


func exit() -> void:
	body.pose(&"")


func _speak(delta: float) -> void:
	_bark_in -= delta
	if _bark_in > 0.0:
		return
	if _barks > 0:
		_barks -= 1
		body.speak(&"bark")
		_bark_in = mind.rng.randf_range(0.9, 1.6)
	elif _growl:
		_growl = false
		body.speak(&"growl")
