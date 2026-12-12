class_name Monster
extends CharacterBody3D
## Cerveau générique d'un monstre : machine à états (un fichier par état dans states/) et déplacement
## sur le navmesh. Les autres responsabilités sont dans les nœuds enfants, créés avec leur
## comportement de base s'ils manquent à la scène : NavAgent (NavigationAgent3D),
## Locomotion (MonsterLocomotion, dérivée par chaque monstre pour animer son modèle), Perception,
## Audio, Attack, LampFx. Un monstre réutilise les états de base ou en remplace / ajoute en
## surchargeant _state_scripts(). Le joueur est injecté par `player`, sinon pris dans le groupe "player".
## Plusieurs joueurs : `player` est la cible courante, choisie par la Perception.
## Réseau : le cerveau ne tourne que chez l'hôte (multiplayer.is_server(), toujours vrai en solo).
## Chez les autres joueurs, le monstre est une marionnette : NetSync (MonsterNetSync) recopie
## position, vitesse, état, cibles de la Locomotion et sons ; seule l'animation tourne localement.

## Le joueur a été attrapé : la séquence d'attaque est finie, l'écran est noir.
signal player_caught(player: Node3D)
signal state_changed(old_state: StringName, new_state: StringName)
## Le joueur vient d'être repéré (début de la traque).
signal player_detected(player: Node3D)
signal chase_started
signal lost_player(last_known_position: Vector3)
## Proximité ressentie 0..1 (sert au vacillement de la lampe ; utilisable pour un son, un effet d'écran...).
signal presence_changed(intensity: float)

## Identifiants des états de base (un monstre peut en ajouter d'autres, voir _state_scripts()).
const WANDER: StringName = &"wander"
const LISTEN: StringName = &"listen"
const INVESTIGATE: StringName = &"investigate"
const STALK: StringName = &"stalk"
const CHASE: StringName = &"chase"
const ATTACK: StringName = &"attack"
const SEARCH: StringName = &"search"
const RECOVER: StringName = &"recover"
## Coup reçu (apply_hit) : étourdi, repoussé, puis fuit.
const HIT: StringName = &"hit"

const BASE_STATES: Dictionary[StringName, GDScript] = {
	WANDER: preload("states/state_wander.gd"),
	LISTEN: preload("states/state_listen.gd"),
	INVESTIGATE: preload("states/state_investigate.gd"),
	STALK: preload("states/state_stalk.gd"),
	CHASE: preload("states/state_chase.gd"),
	ATTACK: preload("states/state_attack.gd"),
	SEARCH: preload("states/state_search.gd"),
	RECOVER: preload("states/state_recover.gd"),
	HIT: preload("states/state_hit.gd"),
}

## Joueur ciblé. Vide : premier nœud du groupe "player".
@export var player: Node3D
@export var start_state: StringName = WANDER
## Fait vaciller la lampe du joueur quand la créature est proche.
@export var affect_player_flashlight: bool = true

@export_group("Vitesses")
@export var prowl_speed: float = 1.4
@export var investigate_speed: float = 2.2
@export var stalk_speed: float = 1.8
@export var search_speed: float = 2.6
@export var chase_speed: float = 7.2
@export var retreat_speed: float = 3.5
@export var acceleration: float = 8.0
## Vitesse de rotation du corps (rad/s) ; doublée en charge.
@export var turn_speed: float = 3.0
## Démarche saccadée : arrêts brusques puis élans en rôdant.
@export_range(0.0, 1.0) var stutter: float = 0.6

@export_group("Rôder")
@export var wander_radius: float = 22.0
@export var listen_time_min: float = 2.0
@export var listen_time_max: float = 5.0
## Chance par seconde de s'arrêter net pour écouter en cours de route.
@export_range(0.0, 1.0) var random_stop_chance: float = 0.05

@export_group("Traque")
## Distance à laquelle il observe le joueur.
@export var stalk_distance: float = 13.0
## Plus près que ça, il charge.
@export var charge_distance: float = 6.5
## Durée d'observation avant la charge, tirée entre ces bornes (raccourcie si la lampe le fixe).
@export var stalk_time_min: float = 6.0
@export var stalk_time_max: float = 14.0
@export var stare_flashlight_multiplier: float = 2.0
@export var stalk_lose_time: float = 6.0

@export_group("Chasse")
@export var lose_sight_time: float = 3.5
## Continue de suivre la vraie position du joueur pendant ce temps après l'avoir perdu de vue (coins).
@export var chase_memory: float = 1.0
@export var grab_range: float = 1.9

@export_group("Fouille")
@export var search_radius: float = 9.0
@export var search_duration: float = 22.0
@export var search_points: int = 4

@export_group("Après l'attaque")
@export var recover_time: float = 12.0

var state: StringName = WANDER
var rng := RandomNumberGenerator.new()

var nav: NavigationAgent3D
var locomotion: MonsterLocomotion
var perception: MonsterPerception
var audio: MonsterAudio
var attack: MonsterAttack
var lamp_fx: MonsterLampFx
var net_sync: MonsterNetSync
## Dernière lueur des yeux demandée (recopiée chez les autres joueurs).
var eye_glow: float = 0.0
## Dernier coup reçu (apply_hit), lu par l'état HIT.
var last_hit: MonsterHit

var _states: Dictionary[StringName, MonsterState] = {}
var _current: MonsterState
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _moving: bool = false
var _move_speed: float = 0.0
var _face_target: Vector3 = Vector3.ZERO
var _has_face_target: bool = false
var _stutter := MonsterStutter.new()
var _stuck_time: float = 0.0
var _presence: float = 0.0
var _started: bool = false
var _local_player: Node3D


func _ready() -> void:
	add_to_group(MonsterHit.GROUP)
	rng.randomize()
	_ensure_components()
	var scripts: Dictionary[StringName, GDScript] = _state_scripts()
	for key: StringName in scripts:
		var script: GDScript = scripts[key]
		var instance: MonsterState = script.new(self)
		_states[key] = instance
	perception.noise_heard.connect(_on_noise_heard)
	locomotion.foot_planted.connect(audio.play_step)
	audio.set_locomotion(locomotion)
	attack.caught.connect(_on_attack_caught)
	attack.released.connect(_on_attack_released)
	perception.target_changed.connect(_bind_player)
	if is_puppet():
		perception.enabled = false
		perception.set_physics_process(false)
	if player != null:
		_bind_player(player)


## Vrai chez un client : le monstre est piloté par l'hôte (MonsterNetSync).
func is_puppet() -> bool:
	return is_inside_tree() and not multiplayer.is_server()


func _physics_process(delta: float) -> void:
	if is_puppet():
		_update_presence()
		return
	perception.locked = state == STALK or state == CHASE or state == ATTACK
	if not is_instance_valid(player):
		player = null  # Joueur parti (déconnexion) : on en reprend un autre.
	if player == null:
		var found: Node = get_tree().get_first_node_in_group(&"player")
		if found is Node3D:
			_bind_player(found as Node3D)
	if not _started:
		_started = true
		state = start_state
		_current = _states[state]
		_current.enter()
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = minf(velocity.y, 0.0)
	_current.physics_update(delta)
	_update_motion(delta)
	_update_presence()
	move_and_slide()


## États du monstre, par identifiant. À surcharger pour remplacer un état de base ou en ajouter :
## `var s := super()`, `s[Monster.WANDER] = preload("mon_etat.gd")`, `return s`.
func _state_scripts() -> Dictionary[StringName, GDScript]:
	return BASE_STATES.duplicate()


# --------------------------------------------------------------------------- API des états

func change_state(new_state: StringName) -> void:
	if _started and new_state == state:
		return
	var old: StringName = state
	if _current != null:
		_current.exit()
	state = new_state
	_current = _states[new_state]
	_started = true
	_current.enter()
	state_changed.emit(old, new_state)


## Nom de l'état en majuscules (« WANDER », « CHASE »...).
func get_state_name() -> String:
	return String(state).to_upper()


## Envoie la créature enquêter sur un point (bruit du monde : porte qui claque, verre brisé...).
func investigate(world_position: Vector3) -> void:
	var investigate_state: MonsterState = _states[INVESTIGATE]
	investigate_state.set(&"target", world_position)
	if state == INVESTIGATE:
		investigate_state.on_noise(world_position, 1.0)
	else:
		change_state(INVESTIGATE)


## Alerte externe : comme un bruit entendu par la créature.
func alert_to(world_position: Vector3, loudness: float = 1.0) -> void:
	_on_noise_heard(world_position, loudness)


## Coup reçu (hôte ; arme d'un joueur) : étourdi, repoussé, puis fuit (état HIT). Sans effet chez
## une marionnette ou pendant une saisie (la séquence d'attaque va à son terme). Vrai si le coup porte.
func apply_hit(hit: MonsterHit) -> bool:
	if is_puppet() or attack.active or hit == null:
		return false
	last_hit = hit
	if state == HIT and _current != null:
		_current.enter()
	else:
		change_state(HIT)
	return true


func move_to(world_position: Vector3, speed: float) -> void:
	nav.target_position = world_position
	_move_speed = speed
	_moving = true
	_stuck_time = 0.0


func stop() -> void:
	_moving = false


func arrived() -> bool:
	return not _moving or nav.is_navigation_finished()


## Faux si le chemin courant s'arrête loin de la cible (navmesh coupé, cible perchée...).
func target_reachable() -> bool:
	return not nav_ready() or nav.is_target_reachable()


## Bloqué depuis plus d'une seconde et demie alors qu'il essaie d'avancer.
func is_stuck() -> bool:
	return _moving and _stuck_time > 1.5


func face(world_position: Vector3) -> void:
	_face_target = world_position
	_has_face_target = true


func face_now(world_position: Vector3) -> void:
	face(world_position)
	var dir: Vector3 = world_position - global_position
	if Vector2(dir.x, dir.z).length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)


func clear_face() -> void:
	_has_face_target = false


func nav_ready() -> bool:
	var map: RID = nav.get_navigation_map()
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	return NavigationServer3D.map_get_closest_point_owner(map, global_position).is_valid()


func closest_nav_point(world_position: Vector3) -> Vector3:
	if not nav_ready():
		return world_position
	return NavigationServer3D.map_get_closest_point(nav.get_navigation_map(), world_position)


## Point du navmesh au hasard autour de center, à au moins 2 m de la créature.
func random_point_near(center: Vector3, radius: float) -> Vector3:
	if not nav_ready():
		return center
	var map: RID = nav.get_navigation_map()
	var best: Vector3 = NavigationServer3D.map_get_closest_point(map, center)
	for i: int in 10:
		var offset := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * radius
		var candidate: Vector3 = NavigationServer3D.map_get_closest_point(map, center + offset)
		if candidate.distance_to(global_position) > 2.0 and candidate.distance_to(center + offset) < 1.5:
			return candidate
	return best


func point_away_from_player(radius: float) -> Vector3:
	var best: Vector3 = random_point_near(global_position, radius)
	if player == null:
		return best
	var best_dist: float = best.distance_to(player.global_position)
	for i: int in 6:
		var candidate: Vector3 = random_point_near(global_position, radius)
		var d: float = candidate.distance_to(player.global_position)
		if d > best_dist:
			best = candidate
			best_dist = d
	return best


func distance_to_player() -> float:
	if player == null or not is_instance_valid(player):
		return INF
	return global_position.distance_to(player.global_position)


func set_eye_glow(value: float) -> void:
	eye_glow = value
	locomotion.set_eye_glow(value)


## Appelés par les états pour émettre les signaux publics.
func announce_detection() -> void:
	player_detected.emit(player)


func announce_chase() -> void:
	chase_started.emit()


func announce_lost(last_known_position: Vector3) -> void:
	lost_player.emit(last_known_position)


## Proximité ressentie 0..1 (voir le signal presence_changed).
func get_presence() -> float:
	return _presence


# --------------------------------------------------------------------------- interne

## Prend les nœuds enfants standard, ou les crée avec leur comportement de base s'ils manquent
## (Locomotion avant Perception, qui s'y branche).
func _ensure_components() -> void:
	nav = get_node_or_null(^"NavAgent") as NavigationAgent3D
	if nav == null:
		nav = NavigationAgent3D.new()
		nav.path_desired_distance = 0.35
		nav.target_desired_distance = 0.9
		nav.path_height_offset = 0.3
		nav.height = 1.8
		nav.radius = 0.45
		nav.path_max_distance = 4.0
		_add_component(nav, &"NavAgent")
	locomotion = get_node_or_null(^"Locomotion") as MonsterLocomotion
	if locomotion == null:
		locomotion = _add_component(MonsterLocomotion.new(), &"Locomotion") as MonsterLocomotion
	perception = get_node_or_null(^"Perception") as MonsterPerception
	if perception == null:
		perception = _add_component(MonsterPerception.new(), &"Perception") as MonsterPerception
	audio = get_node_or_null(^"Audio") as MonsterAudio
	if audio == null:
		audio = _add_component(MonsterAudio.new(), &"Audio") as MonsterAudio
	attack = get_node_or_null(^"Attack") as MonsterAttack
	if attack == null:
		attack = _add_component(MonsterAttack.new(), &"Attack") as MonsterAttack
	lamp_fx = get_node_or_null(^"LampFx") as MonsterLampFx
	if lamp_fx == null:
		lamp_fx = _add_component(MonsterLampFx.new(), &"LampFx") as MonsterLampFx
	net_sync = get_node_or_null(^"NetSync") as MonsterNetSync
	if net_sync == null:
		net_sync = _add_component(MonsterNetSync.new(), &"NetSync") as MonsterNetSync


func _add_component(node: Node, node_name: StringName) -> Node:
	node.name = node_name
	add_child(node)
	return node


func _bind_player(target: Node3D) -> void:
	player = target
	if perception.player != target:
		perception.set_player(target)
	if target is CollisionObject3D:
		locomotion.exclude_from_ground((target as CollisionObject3D).get_rid())


## Joueur de cette machine (celui dont la lampe vacille) : is_local_player(), sinon la cible.
func local_player() -> Node3D:
	if _local_player != null and is_instance_valid(_local_player) and _local_player.is_inside_tree():
		return _local_player
	_local_player = null
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if n is Node3D and (not n.has_method(&"is_local_player") or bool(n.call(&"is_local_player"))):
			_local_player = n as Node3D
			break
	if _local_player == null and player != null and is_instance_valid(player):
		return player
	if _local_player != null:
		var light: SpotLight3D = null
		for node: Node in _local_player.find_children("*", "SpotLight3D", true, false):
			light = node as SpotLight3D
			break
		lamp_fx.flashlight = light if affect_player_flashlight else null
		if _local_player is CollisionObject3D:
			locomotion.exclude_from_ground((_local_player as CollisionObject3D).get_rid())
	return _local_player


func _update_motion(delta: float) -> void:
	var desired := Vector3.ZERO
	if _moving and nav_ready():
		if nav.is_navigation_finished():
			_moving = false
		else:
			var next: Vector3 = nav.get_next_path_position()
			var dir: Vector3 = next - global_position
			dir.y = 0.0
			if dir.length() > 0.01:
				desired = dir.normalized() * _move_speed * _stutter.factor(delta, _move_speed, stutter, rng)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var accel: float = acceleration * (2.0 if _move_speed > 4.0 else 1.0)
	horizontal = horizontal.move_toward(desired, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if _moving and desired.length() > 0.1 and horizontal.length() < 0.15:
		_stuck_time += delta
	elif horizontal.length() > 0.3:
		_stuck_time = 0.0

	var look_dir := Vector3.ZERO
	if _has_face_target:
		look_dir = _face_target - global_position
	elif horizontal.length() > 0.2:
		look_dir = horizontal
	look_dir.y = 0.0
	if look_dir.length() > 0.05:
		var target_yaw: float = atan2(-look_dir.x, -look_dir.z)
		var turn: float = turn_speed * (2.2 if _move_speed > 4.0 else 1.0) * delta
		rotation.y = rotate_toward(rotation.y, target_yaw, turn)


## Proximité ressentie par le joueur de cette machine (sa lampe vacille), quelle que soit la cible.
func _update_presence() -> void:
	var value: float = 0.0
	var me: Node3D = local_player()
	if me != null:
		value = lamp_fx.intensity_for_distance(global_position.distance_to(me.global_position))
		if state == WANDER or state == LISTEN or state == RECOVER:
			value *= 0.6
	if absf(value - _presence) > 0.02 or (value == 0.0 and _presence != 0.0):
		_presence = value
		presence_changed.emit(value)
	lamp_fx.intensity = _presence if affect_player_flashlight else 0.0


func _on_noise_heard(world_position: Vector3, loudness: float) -> void:
	if _current != null:
		_current.on_noise(world_position, loudness)


func _on_attack_caught(target: Node3D) -> void:
	player_caught.emit(target)


func _on_attack_released() -> void:
	change_state(RECOVER)
