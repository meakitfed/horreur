extends Behaviour
## Refus visible d'un ordre : il regarde celui qui parle et penche la tête, bâille ou gémit.
## params : gestures (clips tirés au sort, &"whine" compris).

var _who: Node3D
var _left: float = 0.0


func score() -> float:
	return 1.0 if active or mind.refusal != null else 0.0


func enter() -> void:
	_who = mind.refusal.utterance.speaker
	mind.refusal = null
	body.halt()
	var choices: Array = p(&"gestures", [&"tilt_head", &"yawn", &"whine"])
	var pick: StringName = choices[mind.rng.randi() % choices.size()]
	if pick == &"whine":
		body.speak(&"whine")
		_left = body.play(&"tilt_head")
	else:
		_left = body.play(pick)


func tick(delta: float) -> bool:
	if is_instance_valid(_who) and _who.is_inside_tree():
		gaze = _who.global_position + Vector3.UP * CompanionExpression.HEAD
		body.face(_who.global_position)
	_left -= delta
	return _left > 0.0
