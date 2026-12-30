extends OrderBehaviour
## Garde un endroit (point visé s'il est proche, sinon là où est celui qui parle) : assis, face au dehors, petites
## rondes. Ses sens font le reste : il prévient, et le danger seul le fait bouger. params : radius (m).

var _post := Vector3.INF
var _spot := Vector3.INF
var _left: float = 0.0


func enter() -> void:
	if _post.is_finite() and mind.order.has_meta(&"post"):
		return  # Revient à son poste après un danger.
	var u: Utterance = mind.order.utterance
	_post = u.aim_point if u.has_aim() and u.aim_point.distance_to(u.position) < 8.0 else u.speaker.global_position
	_post = body.closest_point(_post)
	mind.order.set_meta(&"post", true)
	_spot = _post


func tick(delta: float) -> bool:
	if _spot.is_finite():
		if not travel(_spot, pace_for(flat(_spot)), 0.6, delta):
			return true
		_spot = Vector3.INF
		_left = mind.rng.randf_range(12.0, 30.0)
		mind.fulfil()
		var out: Vector3 = flat_dir(_post, mind.position())
		body.face(mind.position() + (out if out != Vector3.ZERO else -mind.companion.global_basis.z) * 5.0)
		body.pose(&"sit" if mind.rng.randf() < 0.7 else &"alert")
	_left -= delta
	if _left <= 0.0:
		body.pose(&"")
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, mind.rng.randf() * TAU)
		_spot = body.closest_point(_post + way * mind.rng.randf_range(0.5, pf(&"radius", 3.0)))
	return true
