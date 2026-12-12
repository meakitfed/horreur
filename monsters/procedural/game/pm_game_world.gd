class_name PMGameWorld
extends PMWorld
## Monde du jeu pour les monstres procéduraux : vrais joueurs (groupe "player"), leurs lampes
## torches, le bruit de leurs pas (allure, comme MonsterPerception), le sol réel (rayon vers le
## bas, repli sur la carte de hauteur) et la navigation du monde (navmesh, chemins).

## Rayon d'audition des pas selon l'allure (m), seuils de vitesse (m/s) : ceux de MonsterPerception.
const HEARING_SPRINT: float = 22.0
const HEARING_WALK: float = 11.0
const SPRINT_SPEED: float = 3.3
const WALK_SPEED: float = 1.8
## Balade : part de temps où le monstre rôde vers les joueurs plutôt qu'autour de lui.
const DRIFT_TO_PLAYERS: float = 0.6
const WANDER_RADIUS: float = 14.0
## Navigation : on ne suit le navmesh que si le monstre en est à moins de cette distance.
const NAV_SNAP: float = 2.0
const PATH_REFRESH: float = 0.8

## Nœud du monde (espace physique, carte de navigation).
var anchor: Node3D
var ctx: GenContext
var noise_radius: float = 0.0

var _last_pos: Dictionary = {}
var _speeds: Dictionary = {}
var _noise_tick: float = 0.0
## Chemins en cache par monstre : id -> [cible, chemin, indice, âge].
var _paths: Dictionary = {}


func _init(world_anchor: Node3D, gen: GenContext) -> void:
	anchor = world_anchor
	ctx = gen
	uneven_ground = true
	notice_bonus = 14.0
	bounds = Rect2(-ctx.map_size * 0.5, -ctx.map_size * 0.5, ctx.map_size, ctx.map_size)


## Joueurs présents (un joueur distant pas encore reçu est caché très bas).
func players() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if anchor == null or not anchor.is_inside_tree():
		return out
	for n: Node in anchor.get_tree().get_nodes_in_group(&"player"):
		var p: Node3D = n as Node3D
		if p != null and p.is_inside_tree() and p.global_position.y > -100.0:
			out.append(p)
	return out


func nearest_player(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for p: Node3D in players():
		var d: float = p.global_position.distance_squared_to(from)
		if d < best_d:
			best = p
			best_d = d
	return best


static func eye_of(p: Node3D) -> Vector3:
	var cam: Node3D = p.get_node_or_null(^"Head/Camera3D") as Node3D
	return cam.global_position if cam != null else p.global_position + Vector3.UP * 1.6


static func flashlight_of(p: Node3D) -> SpotLight3D:
	return p.get_node_or_null(^"Flashlight") as SpotLight3D


func player_eye() -> Vector3:
	return eye_for(Vector3.ZERO)


func eye_for(from: Vector3) -> Vector3:
	var p: Node3D = nearest_player(from)
	return eye_of(p) if p != null else from + Vector3(0.0, 1.6, 1000.0)


func ground_for(from: Vector3) -> Vector3:
	var p: Node3D = nearest_player(from)
	return p.global_position if p != null else from + Vector3(0.0, 0.0, 1000.0)


## Lampe la plus forte sur ce point, parmi celles de tous les joueurs.
func light_exposure(point: Vector3) -> float:
	var best: float = 0.0
	for p: Node3D in players():
		best = maxf(best, _exposure(flashlight_of(p), point))
	return best


func light_origin_for(point: Vector3) -> Vector3:
	var best: float = -1.0
	var at: Vector3 = eye_for(point)
	for p: Node3D in players():
		var light: SpotLight3D = flashlight_of(p)
		var e: float = _exposure(light, point)
		if e > best and light != null:
			best = e
			at = light.global_position
	return at


func _exposure(light: SpotLight3D, point: Vector3) -> float:
	if light == null or not light.is_visible_in_tree() or light.light_energy < 0.05:
		return 0.0
	var to: Vector3 = point - light.global_position
	var dist: float = to.length()
	if dist < 0.01 or dist > light.spot_range:
		return 0.0
	var axis: Vector3 = -light.global_transform.basis.z
	var angle: float = rad_to_deg(axis.angle_to(to / dist))
	var cone: float = light.spot_angle * 1.3
	if angle > cone:
		return 0.0
	return (1.0 - angle / cone) * clampf(1.2 - dist / light.spot_range, 0.0, 1.0)


## Chaque image (appelé par le gestionnaire) : horloge, bruit des pas des joueurs.
func update(delta: float) -> void:
	clock += delta
	_noise_tick -= delta
	var loudest: float = 0.0
	var where: Vector3 = Vector3.ZERO
	for p: Node3D in players():
		var key: int = p.get_instance_id()
		var pos: Vector3 = p.global_position
		var speed: float = float(_speeds.get(key, 0.0))
		if _last_pos.has(key) and delta > 0.0:
			var moved: Vector3 = pos - (_last_pos[key] as Vector3)
			var now: float = Vector2(moved.x, moved.z).length() / delta
			speed = lerpf(speed, 0.0 if now > 20.0 else now, 1.0 - exp(-8.0 * delta))
		_speeds[key] = speed
		_last_pos[key] = pos
		var radius: float = HEARING_SPRINT if speed >= SPRINT_SPEED else (HEARING_WALK if speed >= WALK_SPEED else 0.0)
		if radius > loudest:
			loudest = radius
			where = pos
	if loudest > 0.0 and _noise_tick <= 0.0:
		_noise_tick = 0.6
		noise_radius = loudest
		make_noise(where)


## Bruit extérieur (arme, objet lancé) : porte à radius m ; les pas ne l'écrasent pas aussitôt.
func emit_noise(at: Vector3, radius: float) -> void:
	noise_radius = radius
	_noise_tick = 0.6
	make_noise(at)


func hears_noise(at: Vector3) -> bool:
	return at.distance_to(noise_position) < noise_radius


func pick_wander_point(rng: RandomNumberGenerator, from: Vector3) -> Vector3:
	var center: Vector3 = from
	var p: Node3D = nearest_player(from)
	if p != null and rng.randf() < DRIFT_TO_PLAYERS:
		center = p.global_position
	var a: float = rng.randf() * TAU
	var r: float = rng.randf_range(3.0, WANDER_RADIUS)
	var pt: Vector3 = center + Vector3(cos(a), 0.0, sin(a)) * r
	var map: RID = _nav_map()
	if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0:
		var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, pt)
		if _flat_dist(snapped, pt) < 4.0:
			return snapped
	return pt


func steer_point(m: Node3D, target: Vector3) -> Vector3:
	var map: RID = _nav_map()
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return target
	var key: int = m.get_instance_id()
	var entry: Array = _paths.get(key, [])
	var path: PackedVector3Array
	var i: int = 0
	if entry.is_empty() or _flat_dist(entry[0], target) > 1.0 or clock - float(entry[3]) > PATH_REFRESH:
		var start: Vector3 = NavigationServer3D.map_get_closest_point(map, m.global_position)
		if _flat_dist(start, m.global_position) > NAV_SNAP:
			_paths.erase(key)
			return target  # hors du navmesh (forêt) : tout droit
		path = NavigationServer3D.map_get_path(map, m.global_position, target, true)
		_paths[key] = [target, path, 0, clock]
	else:
		path = entry[1]
		i = int(entry[2])
	while i < path.size() and _flat_dist(path[i], m.global_position) < 0.7:
		i += 1
	if _paths.has(key):
		(_paths[key] as Array)[2] = i
	if i >= path.size():
		return target
	return path[i]


func settle(_m: Node3D, pos: Vector3, _margin: float) -> Vector3:
	pos.y = ground_at(pos)
	return pos


## Sol réel : premier obstacle sous un point (sols des maisons compris), sinon la carte de hauteur.
func ground_at(pos: Vector3) -> float:
	var fallback: float = ctx.height.sample(Vector2(pos.x, pos.z)) if ctx.height != null else pos.y
	if anchor == null or not anchor.is_inside_tree():
		return fallback
	var space: PhysicsDirectSpaceState3D = anchor.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.2, pos + Vector3.DOWN * 6.0, 1)
	var skip: Array[RID] = []
	for p: Node3D in players():
		if p is CollisionObject3D:
			skip.append((p as CollisionObject3D).get_rid())
	q.exclude = skip
	var hit: Dictionary = space.intersect_ray(q)
	return (hit[&"position"] as Vector3).y if not hit.is_empty() else fallback


func forget(m: Node3D) -> void:
	super.forget(m)
	_paths.erase(m.get_instance_id())


func _nav_map() -> RID:
	if anchor == null or not anchor.is_inside_tree():
		return RID()
	return anchor.get_world_3d().navigation_map


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
