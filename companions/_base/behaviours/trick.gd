extends OrderBehaviour
## Un tour demandé : geste (patte), attitude (sur le dos) ou voix. Paramètres de la règle : clip, pose, sound.

var _step: int = 0
var _left: float = 0.0


func enter() -> void:
	_step = 0
	_left = 0.2
	body.halt()


func tick(delta: float) -> bool:
	var who: Node3D = speaker()
	if who != null:
		gaze = who.global_position + Vector3.UP * CompanionExpression.HEAD
		body.face(who.global_position)
	_left -= delta
	if _left > 0.0:
		return true
	_step += 1
	var clip: StringName = rp(&"clip", &"")
	var pose: StringName = rp(&"pose", &"")
	var sound: StringName = rp(&"sound", &"")
	if _step == 1 and mind.tuning.level(clip) > 0:
		body.pose(&"sit")  # Donner la patte se fait assis.
		_left = 0.9
		return true
	if pose != &"":
		body.pose(pose)
		if _step > 2:
			mind.fulfil()
		_left = 1.0
		return true  # Tenu jusqu'à la fin de l'ordre.
	if _step > 3:
		return false
	if clip != &"":
		_left = body.play(clip)
	elif sound != &"":
		body.speak(sound)
		_left = 1.1
	mind.fulfil()
	return true
