class_name CompanionMover
extends RefCounted
## Déplacement d'un compagnon sur le navmesh : il avance dans la direction où il regarde, tourne en
## avançant, ralentit dans les virages serrés et avant l'arrivée. Sans navmesh, il reste sur place.
## Ne bouge que chez l'hôte (CompanionBody.remote : le corps est posé par le réseau).

## Écart de hauteur (m) toléré pour être arrivé.
const REACH_HEIGHT := 1.2
## Au repos, le sol est revérifié à cet intervalle (s).
const REST_CHECK := 0.25
## Relevé des joueurs et des monstres à ne pas gêner (s).
const OTHERS_CHECK := 1.0
## Sans progrès depuis ce temps (s), il longe l'obstacle au pas, corps de travers s'il le faut.
const SNAG_TIME := 0.5
## Longueur (m) du museau et de la croupe devant et derrière son centre ; relevé des murs (s) et rappel (1/s).
const NOSE := 0.62
const RUMP := 0.5
const WALL_CHECK := 0.05
const WALL_FORCE := 6.0
## Navmesh revérifié au plus à cet intervalle (ms) : la recherche parcourt tous ses polygones.
const NAV_CHECK_MS := 1000
## Accroché au bord d'une rampe : hauteur (m) qu'il peut gagner en s'y hissant, au moins et au plus, et avancées (m) essayées.
const HOIST := Vector2(0.25, 1.2)
const HOIST_REACH: Array[float] = [0.0, 0.25, 0.5, 0.75]

var root: CharacterBody3D
var nav: NavigationAgent3D
var tuning: CompanionTuning
## Vitesse maximale imposée (boiterie) ; INF : aucune.
var speed_cap: float = INF
## Vitesse réelle au sol (m/s) et rotation (rad/s).
var speed: float = 0.0
var turn_rate: float = 0.0
var moving: bool = false
var target := Vector3.ZERO
var pace: StringName = &"walk"
var doors: CompanionDoors
## Porte fermée qui l'arrête (null : aucune).
var door: Node3D:
	get:
		return doors.door if is_instance_valid(doors.door) else null
	set(value):
		doors.door = value
## Le dernier chemin s'arrêtait loin de sa cible : elle est sur un autre morceau du navmesh.
var cut_off: bool = false
## Corps qui ne comptent pas comme du décor (lui, joueurs, monstres), pour les rayons.
var ignored: Array[RID] = []

var _stop: float = 0.5
var _has_face: bool = false
var _face := Vector3.ZERO
var _drive: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _anchor := Vector3.ZERO
var _stuck: float = 0.0
## Dernier mur touché depuis que _stuck court (normale horizontale).
var _wall := Vector3.ZERO
var _rest: float = 0.0
var _others_in: float = 0.0
var _players: Array[Node3D] = []
var _wall_push := Vector3.ZERO
var _wall_in: float = 0.0
var _next := Vector3.ZERO
var _nav_ok: bool = false
var _nav_map := RID()
var _nav_iteration: int = 0
var _nav_checked: int = 0


func _init(p_root: CharacterBody3D, p_nav: NavigationAgent3D, p_tuning: CompanionTuning) -> void:
	root = p_root
	nav = p_nav
	tuning = p_tuning
	doors = CompanionDoors.new(root, tuning)


## Vrai si le déplacement commence ou continue ; faux s'il y est déjà.
func go_to(point: Vector3, p_pace: StringName, stop: float) -> bool:
	_stop = maxf(stop, 0.05)
	pace = p_pace
	_has_face = false
	if _at(point):
		target = point
		moving = false
		cut_off = false
		return false
	if not moving or target.distance_to(point) > tuning.repath_distance:
		nav.target_position = point
		target = point
	if not moving:
		moving = true
		_reset_stuck()
	return true


func halt() -> void:
	moving = false
	_reset_stuck()


func face(point: Vector3) -> void:
	_face = point
	_has_face = true


## Bloqué depuis un moment alors qu'il essaie d'avancer.
func is_stuck() -> bool:
	return moving and _stuck > tuning.stuck_time


## Faux si le chemin s'arrête loin de la cible.
func target_reachable() -> bool:
	return nav_ready() and nav.is_target_reachable()


func nav_ready() -> bool:
	var map: RID = nav.get_navigation_map()
	var iteration: int = NavigationServer3D.map_get_iteration_id(map) if map.is_valid() else 0
	if iteration == 0:
		_nav_ok = false
		return false
	var now: int = Time.get_ticks_msec()
	if _nav_ok and map == _nav_map and (iteration == _nav_iteration or now - _nav_checked < NAV_CHECK_MS):
		return true
	_nav_map = map
	_nav_iteration = iteration
	_nav_checked = now
	_nav_ok = NavigationServer3D.map_get_closest_point_owner(map, root.global_position).is_valid()
	return _nav_ok


func closest_point(point: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(nav.get_navigation_map(), point) if nav_ready() else point


## Chemin d'un point à un autre ; il s'arrête au plus près si rien ne les relie.
func path_between(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(nav.get_navigation_map(), from, to, true, nav.navigation_layers) if nav_ready() else PackedVector3Array()


func teleport(point: Vector3, yaw: float) -> void:
	root.global_position = point
	root.rotation.y = yaw
	root.velocity = Vector3.ZERO
	root.reset_physics_interpolation()
	_drive = 0.0
	turn_rate = 0.0
	door = null
	cut_off = false
	halt()


## Une image physique. rooted : le corps ne peut ni avancer ni tourner ; seated : assis ou couché.
func step(delta: float, rooted: bool, seated: bool) -> void:
	var heading: Vector3 = _heading() if moving else Vector3.ZERO
	doors.watch(delta, moving, heading, ignored)
	var held: bool = rooted or seated
	var want_yaw: float = root.rotation.y
	if heading != Vector3.ZERO:
		want_yaw = atan2(-heading.x, -heading.z)
	elif _has_face:
		var to: Vector3 = _face - root.global_position
		if Vector2(to.x, to.z).length() > 0.1:
			want_yaw = atan2(-to.x, -to.z)
	var angle: float = 0.0 if held else wrapf(want_yaw - root.rotation.y, -PI, PI)
	_turn(angle, delta)
	var wanted: float = 0.0
	if heading != Vector3.ZERO and not held:
		wanted = _wanted_speed(absf(angle))
	_drive = move_toward(_drive, wanted, (tuning.acceleration if wanted > _drive else tuning.braking) * delta)
	_feel_walls(delta)
	var push: Vector3 = Vector3.ZERO if held else _push(heading) + _wall_push
	_slide(angle, push, delta)
	_track_stuck(delta, held)


# --------------------------------------------------------------------------- interne

func _at(point: Vector3) -> bool:
	var to: Vector3 = point - root.global_position
	return Vector2(to.x, to.z).length() <= _stop and absf(to.y) < REACH_HEIGHT


## Direction (horizontale, unitaire) du prochain point du chemin ; zéro : rien à faire.
func _heading() -> Vector3:
	if not nav_ready():
		return Vector3.ZERO
	if _at(target):
		moving = false
		cut_off = false
		return Vector3.ZERO
	_next = nav.get_next_path_position()
	if nav.is_navigation_finished():
		moving = false
		cut_off = not nav.is_target_reachable()
		return Vector3.ZERO
	var dir: Vector3 = _next - root.global_position
	dir.y = 0.0
	if dir.length() < 0.01:
		return Vector3.ZERO
	dir = dir.normalized()
	if _snagged() and _wall != Vector3.ZERO:
		dir = (dir + _wall * 0.9).normalized()  # Accroché à un coin : il s'en décolle.
	return dir


## Accroché à un meuble ou un coin de mur depuis un court instant (avant de se dire bloqué).
func _snagged() -> bool:
	return _stuck > SNAG_TIME


func _wanted_speed(angle: float) -> float:
	var v: float = minf(tuning.paces.get(pace, 1.0), speed_cap)
	var free: float = deg_to_rad(tuning.turn_free_angle)
	var tight: float = deg_to_rad(tuning.turn_stop_angle)
	if _snagged():
		return minf(v, tuning.paces.get(&"walk", 1.0))
	v *= lerpf(1.0, 0.08, smoothstep(free, tight, angle))
	if nav.get_current_navigation_path_index() < nav.get_current_navigation_path().size() - 1:
		return v  # Encore un virage avant l'arrivée.
	var to: Vector3 = target - root.global_position
	var left: float = maxf(Vector2(to.x, to.z).length() - _stop, 0.0)
	return minf(v, sqrt(2.0 * tuning.braking * 0.7 * left) + 0.25)


func _turn(angle: float, delta: float) -> void:
	var top: float = tuning.paces.get(&"run", 6.0)
	var limit: float = lerpf(tuning.turn_slow, tuning.turn_fast, clampf(speed / top, 0.0, 1.0))
	# Ralentit avant d'atteindre le cap (freinage régulier), sans osciller.
	var rate: float = signf(angle) * minf(limit, sqrt(1.4 * tuning.turn_acceleration * absf(angle)))
	if absf(angle) < 0.03:
		rate = angle * 6.0
	turn_rate = move_toward(turn_rate, rate, tuning.turn_acceleration * delta)
	root.rotation.y = wrapf(root.rotation.y + turn_rate * delta, -PI, PI)


func _slide(angle: float, push: Vector3, delta: float) -> void:
	if _drive < 0.001 and push == Vector3.ZERO and root.is_on_floor():
		speed = 0.0
		_rest -= delta
		if _rest > 0.0:
			return
	_rest = REST_CHECK
	var crab: float = PI if _snagged() and moving else deg_to_rad(tuning.crab_angle)
	var yaw: float = root.rotation.y + clampf(angle, -crab, crab)
	var flat: Vector3 = Vector3(-sin(yaw), 0.0, -cos(yaw)) * _drive + push
	var fall: float = minf(root.velocity.y, 0.0) if root.is_on_floor() else root.velocity.y - _gravity * delta
	root.velocity = Vector3(flat.x, fall, flat.z)
	root.move_and_slide()
	if root.is_on_wall():
		_wall = root.get_wall_normal()
		_wall.y = 0.0
	if moving and _snagged():
		_hoist()
	var real: Vector3 = root.get_real_velocity()
	speed = Vector2(real.x, real.z).length()
	# Contre un mur, l'élan retombe (les pattes ne galopent pas sur place).
	_drive = minf(_drive, speed + push.length() + maxf(tuning.acceleration * 0.12, 0.2))


## Petit, il bute contre le bord d'une rampe de perron ou passe dessous au lieu de monter dessus : accroché alors que
## son chemin continue plus haut, il s'y hisse, au premier appui trouvé dans cette direction.
func _hoist() -> void:
	var here: Vector3 = root.global_position
	var rise: float = _next.y - here.y
	if rise < HOIST.x or rise > HOIST.y or (_wall == Vector3.ZERO and _wall_push == Vector3.ZERO):
		return
	var ahead: Vector3 = _next - here
	ahead.y = 0.0
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	for reach: float in HOIST_REACH:
		var top: Vector3 = here + ahead.limit_length(reach) + Vector3.UP * (rise + 0.4)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * (rise + 0.4 - HOIST.x), root.collision_mask, ignored))
		if hit.is_empty() or (hit.normal as Vector3).y < 0.6:
			continue
		var at := Transform3D(root.global_basis, (hit.position as Vector3) + Vector3.UP * 0.1)
		if not root.test_move(at, Vector3.ZERO):
			root.global_position = at.origin
			root.velocity = Vector3.ZERO
			_reset_stuck()
			return


## Il cède la place aux joueurs trop près ; en marche, il les contourne sans ralentir.
func _push(heading: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for v: Variant in _players:
		if not is_instance_valid(v):  # Joueur parti.
			continue
		var p: Node3D = v
		if not p.is_inside_tree():
			continue
		var away: Vector3 = root.global_position - p.global_position
		if absf(away.y) > 1.0:
			continue
		away.y = 0.0
		var d: float = away.length()
		if d < tuning.push_radius:
			var dir: Vector3 = away / d if d > 0.02 else root.global_basis.x
			if heading != Vector3.ZERO:
				var side: Vector3 = heading.cross(Vector3.UP)
				dir = side if dir.dot(side) >= 0.0 else -side
			out += dir * tuning.push_speed * smoothstep(1.0, 0.6, d / tuning.push_radius)
	return out if out.length() > 0.05 else Vector3.ZERO


## Sa capsule est ronde, lui est long : un mur contre le museau ou la croupe le repousse.
func _feel_walls(delta: float) -> void:
	_wall_in -= delta
	if _wall_in > 0.0:
		return
	_wall_in = WALL_CHECK
	_wall_push = Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var skip: Array[RID] = ignored + doors.open_rids()
	var from: Vector3 = root.global_position + Vector3.UP * CompanionDoors.EYE
	for reach: float in [-NOSE, RUMP] as Array[float]:
		var q := PhysicsRayQueryParameters3D.create(from, from + root.global_basis.z * reach, root.collision_mask, skip)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.6:
			continue
		var out: Vector3 = hit.normal
		out.y = 0.0
		_wall_push += out.normalized() * (absf(reach) - from.distance_to(hit.position as Vector3)) * WALL_FORCE


func _track_stuck(delta: float, held: bool) -> void:
	if not moving:
		return
	if _anchor.distance_to(root.global_position) > tuning.stuck_distance:
		_reset_stuck()
	elif not held:
		var before: float = _stuck
		_stuck += delta
		if before < tuning.stuck_time * 0.5 and _stuck >= tuning.stuck_time * 0.5:
			nav.target_position = target  # Nouveau chemin avant de se dire bloqué.


func _reset_stuck() -> void:
	_stuck = 0.0
	_wall = Vector3.ZERO
	_anchor = root.global_position if root.is_inside_tree() else Vector3.ZERO


## Joueurs et monstres sont sur la couche du décor : ils ne se gênent jamais avec lui. À chaque image physique,
## même pour un corps posé par le réseau.
func watch_others(delta: float) -> void:
	_others_in -= delta
	if _others_in > 0.0:
		return
	_others_in = OTHERS_CHECK
	_players.clear()
	ignored = [root.get_rid()]
	for n: Node in root.get_tree().get_nodes_in_group(&"player"):
		if n is Node3D:
			_players.append(n as Node3D)
		_ignore(n)
	for n: Node in root.get_tree().get_nodes_in_group(MonsterHit.GROUP):
		_ignore(n)


func _ignore(n: Node) -> void:
	if n is PhysicsBody3D and n != root:
		root.add_collision_exception_with(n)
		ignored.append((n as PhysicsBody3D).get_rid())
