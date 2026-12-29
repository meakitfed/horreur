class_name CompanionRescue
extends RefCounted
## Jamais perdu ni bloqué longtemps : trop loin de son maître, ou coincé, et hors de vue de tous, il réapparaît
## derrière quelque chose, pas trop loin de lui.

const TRIES := 10

var _mind: CompanionMind
var _lost: float = 0.0
var _stuck: float = 0.0


func _init(mind: CompanionMind) -> void:
	_mind = mind


func tick(delta: float) -> void:
	var t: CompanionTuning = _mind.tuning
	var leader: Node3D = _mind.leader()
	if leader == null or _mind.dead or _mind.downed > 0.0 or _mind.order != null:
		_lost = 0.0
		_stuck = 0.0
		return
	_lost = _lost + delta if _mind.distance_to(leader) > t.lost_distance else 0.0
	if _mind.companion.body.is_stuck():
		_stuck += delta
	elif _mind.companion.body.speed() > 0.3:
		_stuck = 0.0
	if _lost < t.lost_time and _stuck < t.stuck_rescue_time:
		return
	if seen(_mind.position()):
		return
	var at: Vector3 = _place_near(leader)
	if at.is_finite():
		_lost = 0.0
		_stuck = 0.0
		var to: Vector3 = leader.global_position - at
		_mind.companion.body.teleport(at, atan2(-to.x, -to.z))


## Un joueur assez proche a ce point dans son champ, sans rien entre les deux.
func seen(point: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = _mind.companion.get_world_3d().direct_space_state
	for p: Node3D in _mind.players():
		var eye: Vector3 = p.global_position + Vector3.UP * 1.6
		var to: Vector3 = point + Vector3.UP * 0.4 - eye
		if to.length() > _mind.tuning.witness_range:
			continue
		var head: Node3D = p.get_node_or_null(^"Head") as Node3D
		if to.length() > 3.0 and (-(head if head != null else p).global_basis.z).angle_to(to) > deg_to_rad(65.0):
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, eye + to, 1, _mind.companion.body.mover.ignored)
		if space.intersect_ray(q).is_empty():
			return true
	return false


func _place_near(leader: Node3D) -> Vector3:
	var span: Vector2 = _mind.tuning.rejoin_distance
	for i: int in TRIES:
		var offset: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _mind.rng.randf() * TAU) * _mind.rng.randf_range(span.x, span.y)
		var at: Vector3 = _mind.companion.body.closest_point(leader.global_position + offset)
		if absf(at.distance_to(leader.global_position) - offset.length()) < 4.0 and not seen(at):
			return at
	return Vector3.INF
