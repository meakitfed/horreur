extends Behaviour
## Son maître est mort ou parti : il va là où il l'a vu pour la dernière fois, s'y couche et gémit.
## params : howl (chance de hurler une fois ; les monstres l'entendent).

var _howls: bool = false
var _there: float = 0.0


func score() -> float:
	return 1.0 if mind.masters.mourned != 0 and mind.master_point.is_finite() else 0.0


func enter() -> void:
	_howls = mind.rng.randf() < pf(&"howl", 0.3)
	_there = 0.0


func tick(delta: float) -> bool:
	whine(delta, 5.0, 12.0)
	if _there <= 0.0 and not travel(mind.master_point, &"trot", 1.2, delta):
		return true
	_there += delta
	if _there < 3.0:
		gaze = mind.master_point
		return true
	if _howls:
		_howls = false
		body.pose(&"sit")
		body.speak(&"howl")
	elif _there > 14.0:
		body.pose(&"rest")
	return true


func exit() -> void:
	body.pose(&"")
