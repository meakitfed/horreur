extends OrderBehaviour
## Va au point visé, renifle, attend. Rien de visé, ou hors d'atteinte : il ne comprend pas.
## params : wait (s), reach (m).

var _point := Vector3.INF
var _wait: float = 0.0
var _arrived: bool = false


func enter() -> void:
	_point = mind.order.target_point
	if _point.is_finite():
		_point = body.closest_point(_point)
	_wait = pf(&"wait", 6.0)
	_arrived = false


func tick(delta: float) -> bool:
	if not _point.is_finite():
		return give_up()
	if not _arrived:
		if not travel(_point, pace_for(flat(_point)), 0.6, delta):
			return true
		if flat(_point) > pf(&"reach", 2.5):
			return give_up()
		_arrived = true
		mind.fulfil()
		body.play(&"sniff")
	_wait -= delta
	return _wait > 0.0
