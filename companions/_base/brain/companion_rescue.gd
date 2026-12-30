class_name CompanionRescue
extends RefCounted
## Jamais perdu ni bloqué longtemps : trop loin de celui qu'il suit, coincé, arrêté par une porte ou sur un morceau
## de navmesh isolé, et hors de vue de tous, il réapparaît derrière quelque chose, pas trop loin de lui.

## Un point de retour est relié à celui qu'il suit si le chemin finit à moins de ça (m).
const LINKED := 2.0
## Détour (fois la distance) au-delà duquel un point est jugé du mauvais côté.
const DETOUR := 3.0

var _mind: CompanionMind
var _lost: float = 0.0
## Temps passé sans pouvoir avancer ; il redescend quand il marche librement, et repart de zéro près de lui.
var _stuck: float = 0.0


func _init(mind: CompanionMind) -> void:
	_mind = mind


func tick(delta: float) -> void:
	var t: CompanionTuning = _mind.tuning
	var goal: Node3D = _goal()
	if goal == null or _mind.dead or _mind.downed > 0.0:
		_lost = 0.0
		_stuck = 0.0
		return
	var body: CompanionBody = _mind.companion.body
	var gap: float = _mind.distance_to(goal)
	_lost = _lost + delta if gap > t.lost_distance else 0.0
	if gap < t.rescue_from:
		_stuck = 0.0
	elif body.is_stuck() or body.blocked_by_door() or body.cut_off():
		_stuck += delta
	elif body.speed() > 0.3:
		_stuck = maxf(_stuck - delta, 0.0)
	if _lost < t.lost_time and _stuck < t.stuck_rescue_time:
		return
	# Derrière une porte tout près, il attend : le déplacer l'éloignerait.
	if (gap < t.rejoin_distance.x and not body.cut_off()) or seen(_mind.position()):
		return
	var at: Vector3 = _place_near(goal)  # Un essai par passage : la recherche est chère.
	if at.is_finite():
		_lost = 0.0
		_stuck = 0.0
		var to: Vector3 = goal.global_position - at
		body.teleport(at, atan2(-to.x, -to.z))


## Celui qu'il doit pouvoir rejoindre : qui l'a appelé, sinon son maître ; null tant qu'un autre ordre le retient.
func _goal() -> Node3D:
	if _mind.order == null:
		return _mind.leader()
	return _mind.player_of(_mind.order.utterance.peer) if _mind.rule.joins else null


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


## Bord le plus proche du bon morceau de navmesh s'il était isolé ; sinon un point tiré au sort à bonne distance,
## d'où l'on peut le rejoindre. INF : pas cette fois.
func _place_near(goal: Node3D) -> Vector3:
	var body: CompanionBody = _mind.companion.body
	var from: Vector3 = goal.global_position
	if body.cut_off():
		var way: PackedVector3Array = body.path_between(from, _mind.position())
		var edge: Vector3 = way[way.size() - 1] if not way.is_empty() else Vector3.INF
		if edge.distance_to(from) < _mind.distance_to(goal) + 2.0 and not seen(edge):
			return edge
	var span: Vector2 = _mind.tuning.rejoin_distance
	var offset: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _mind.rng.randf() * TAU) * _mind.rng.randf_range(span.x, span.y)
	var at: Vector3 = body.closest_point(from + offset)
	if absf(at.distance_to(from) - offset.length()) > 4.0 or seen(at):
		return Vector3.INF
	var path: PackedVector3Array = body.path_between(at, from)
	if path.is_empty() or path[path.size() - 1].distance_to(body.closest_point(from)) > LINKED:
		return Vector3.INF
	var length: float = 0.0
	for i: int in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
	return at if length < offset.length() * DETOUR else Vector3.INF
