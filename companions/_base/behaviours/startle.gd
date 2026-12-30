extends Behaviour
## Sursaut : bruit violent, tonnerre. Bref recul, oreilles couchées, regard vers le bruit.

var _left: float = 0.0


func score() -> float:
	return 1.0 if active or mind.startled > pf(&"threshold", 0.3) else 0.0


func enter() -> void:
	var strong: bool = mind.startled > 0.65
	mind.startled = 0.0
	gaze = mind.startle_point
	body.halt()
	_left = minf(body.play(&"hit" if not strong else &"fear"), pf(&"longest", 1.6))
	if strong and mind.silent <= 0.0 and mind.rng.randf() < 0.4:
		body.speak(&"whine")


func tick(delta: float) -> bool:
	_left -= delta
	return _left > 0.0
