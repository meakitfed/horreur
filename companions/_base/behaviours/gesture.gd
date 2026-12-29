extends Behaviour
## Petite envie, tout en données : un geste, une attitude, parfois un tour à côté d'abord.
## params : clips (joués l'un après l'autre), pose, hold (Vector2, s), step (m : va d'abord un peu plus loin),
## to_player (m : se place devant un ami), sound, noise ; et ceux de Behaviour.urge().

var _left: float = 0.0
var _clips: Array = []
var _spot := Vector3.INF
var _friend: Node3D


func score() -> float:
	return 1.0 if active else urge()


func enter() -> void:
	_clips = (p(&"clips", []) as Array).duplicate()
	_left = 0.0
	_spot = Vector3.INF
	_friend = friend(pf(&"near_player", 0.0)) if p(&"to_player", 0.0) else null
	var step: float = pf(&"step", 0.0)
	if step > 0.0:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, mind.rng.randf() * TAU) * mind.rng.randf_range(0.5, step)
		_spot = body.closest_point(mind.position() + way)
	if _clips.is_empty():
		_settle()


func tick(delta: float) -> bool:
	if is_instance_valid(_friend):
		gaze = _friend.global_position + Vector3.UP * CompanionExpression.HEAD
		if not travel(_friend.global_position, &"trot", pf(&"to_player", 1.5), delta) and _left <= 0.0:
			return true
		body.face(_friend.global_position)
	elif _spot.is_finite():
		if not travel(_spot, &"walk", 0.3, delta):
			return true
		_spot = Vector3.INF
	_left -= delta
	if _left > 0.0:
		return true
	if _clips.is_empty():
		return false
	_left = body.play(_clips.pop_front() as StringName)
	var sound: StringName = p(&"sound", &"")
	if sound != &"" and mind.silent <= 0.0 and mind.rng.randf() < pf(&"sound_chance", 1.0):
		body.speak(sound, pf(&"noise", -1.0))
	if _clips.is_empty():
		_settle()
	return true


func exit() -> void:
	body.pose(&"")


func _settle() -> void:
	if def.params.has(&"pose"):
		body.pose(p(&"pose", &""))
	_left += span(&"hold", Vector2.ZERO)
