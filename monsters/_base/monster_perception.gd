class_name MonsterPerception
extends Node
## Sens de la créature.
## - Vue : cône + rayon d'occlusion, portée accrue quand la lampe du joueur est allumée ;
##   une lampe braquée sur la créature la trahit même hors du cône.
## - Ouïe : bruit estimé à partir de la vitesse du joueur (accroupi / marche / sprint), étouffé par les murs.
## - « awareness » (0..1) monte tant que le joueur est vu, redescend sinon : la détection n'est pas instantanée.

signal noise_heard(world_position: Vector3, loudness: float)
signal player_spotted(player: Node3D)
signal player_lost_sight(last_known_position: Vector3)

@export var enabled: bool = true
## Couches qui bloquent la vue et étouffent le son.
@export_flags_3d_physics var occlusion_mask: int = 1
## Origine des rayons de vue, dans le repère du corps : dans le corps (la tête peut frôler un mur
## et regarder à travers).
@export var eye_offset: Vector3 = Vector3(0.0, 1.25, -0.3)
## Hauteur du centre du corps (cible de la lampe du joueur).
@export var body_center_height: float = 1.1

@export_group("Vue")
@export var sight_range: float = 20.0
## Portée quand la lampe du joueur est allumée (on voit la lumière dans le noir).
@export var sight_range_flashlight: float = 32.0
## Angle total du champ de vision.
@export_range(10.0, 360.0) var sight_fov_degrees: float = 150.0
## En deçà de cette distance, la créature sent le joueur même sans le voir.
@export var proximity_sense: float = 2.2
## Vitesse de montée de l'attention quand le joueur est bien visible (par seconde).
@export var awareness_gain: float = 1.6
@export var awareness_decay: float = 0.12

@export_group("Ouïe")
@export var hearing_sprint: float = 22.0
@export var hearing_walk: float = 11.0
@export var hearing_crouch: float = 3.0
## Facteur de portée quand un mur sépare le joueur de la créature.
@export_range(0.0, 1.0) var wall_muffle: float = 0.45
## Seuils de vitesse du joueur (m/s) pour classer son allure.
@export var sprint_speed_threshold: float = 3.3
@export var walk_speed_threshold: float = 1.8

var player: Node3D
var awareness: float = 0.0
var can_see_player: bool = false
## Force du signal visuel ce tick (0..1).
var visibility: float = 0.0
var flashlight_on: bool = false
var flashlight_on_me: bool = false
var last_known_position: Vector3 = Vector3.ZERO
var time_since_seen: float = INF
var player_speed: float = 0.0

var _monster: CharacterBody3D
var _locomotion: MonsterLocomotion
var _flashlight: SpotLight3D
var _player_camera: Camera3D
var _last_player_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
var _tick: float = 0.0
var _hear_cooldown: float = 0.0
var _was_seeing: bool = false


func _ready() -> void:
	_monster = get_parent() as CharacterBody3D
	_locomotion = get_parent().get_node_or_null(^"Locomotion") as MonsterLocomotion


## Branche un joueur (sinon il est cherché dans le groupe "player").
func set_player(target: Node3D) -> void:
	player = target
	_flashlight = null
	_player_camera = null
	_has_last_pos = false
	if player == null:
		return
	for node: Node in player.find_children("*", "SpotLight3D", true, false):
		_flashlight = node as SpotLight3D
		break
	for node: Node in player.find_children("*", "Camera3D", true, false):
		_player_camera = node as Camera3D
		break


func reset() -> void:
	awareness = 0.0
	can_see_player = false
	visibility = 0.0
	time_since_seen = INF
	_was_seeing = false


## Position des yeux du joueur.
func get_player_eye() -> Vector3:
	if _player_camera != null and is_instance_valid(_player_camera):
		return _player_camera.global_position
	return player.global_position + Vector3.UP * 1.5


func get_player_flashlight() -> SpotLight3D:
	return _flashlight


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		var found: Node = get_tree().get_first_node_in_group(&"player")
		if found is Node3D:
			set_player(found as Node3D)
		else:
			return
	_update_player_speed(delta)
	time_since_seen += delta
	_hear_cooldown -= delta
	if not enabled:
		can_see_player = false
		visibility = 0.0
		awareness = maxf(0.0, awareness - awareness_decay * delta)
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.1
		_sense()
	if can_see_player:
		awareness = minf(1.0, awareness + visibility * awareness_gain * delta)
		time_since_seen = 0.0
	else:
		awareness = maxf(0.0, awareness - awareness_decay * delta)


func _update_player_speed(delta: float) -> void:
	var pos: Vector3 = player.global_position
	if _has_last_pos and delta > 0.0:
		var moved: Vector3 = pos - _last_player_pos
		var speed: float = Vector2(moved.x, moved.z).length() / delta
		# Une téléportation ne doit pas compter comme un sprint.
		if speed > 20.0:
			speed = 0.0
		player_speed = lerpf(player_speed, speed, 1.0 - exp(-8.0 * delta))
	_last_player_pos = pos
	_has_last_pos = true


func _sense() -> void:
	var eye: Vector3 = _eye()
	var target: Vector3 = get_player_eye()
	var dist: float = eye.distance_to(target)
	flashlight_on = _flashlight != null and is_instance_valid(_flashlight) and _flashlight.is_visible_in_tree() and _flashlight.light_energy > 0.05
	flashlight_on_me = flashlight_on and _light_points_at_me()

	# --- Vue
	visibility = 0.0
	var range_limit: float = sight_range_flashlight if flashlight_on else sight_range
	var seen: bool = false
	if dist <= proximity_sense:
		seen = true
		visibility = 1.0
	elif dist <= range_limit:
		var in_cone: bool = _in_view_cone(target)
		if in_cone or flashlight_on_me:
			if _line_clear(eye, target) or _line_clear(eye, player.global_position + Vector3.UP * 0.6):
				seen = true
				var closeness: float = 1.0 - dist / range_limit
				visibility = clampf(0.25 + closeness * 1.1, 0.0, 1.0)
				if flashlight_on:
					visibility *= 1.35
				if flashlight_on_me:
					visibility *= 1.6
				if player_speed < 0.3:
					visibility *= 0.65
				if not in_cone:
					visibility *= 0.7
				visibility = clampf(visibility, 0.0, 1.0)
	can_see_player = seen
	if seen:
		last_known_position = player.global_position
	if seen and not _was_seeing:
		player_spotted.emit(player)
	elif not seen and _was_seeing:
		player_lost_sight.emit(last_known_position)
	_was_seeing = seen

	# --- Ouïe
	if _hear_cooldown <= 0.0 and not seen:
		var radius: float = 0.0
		if player_speed >= sprint_speed_threshold:
			radius = hearing_sprint
		elif player_speed >= walk_speed_threshold:
			radius = hearing_walk
		elif player_speed >= 0.25:
			radius = hearing_crouch
		if radius > 0.0:
			var flat: float = _monster.global_position.distance_to(player.global_position)
			if not _line_clear(eye, target):
				radius *= wall_muffle
			if flat < radius:
				_hear_cooldown = 0.6
				noise_heard.emit(player.global_position, 1.0 - flat / radius)


func _eye() -> Vector3:
	return _monster.global_transform * eye_offset


func _in_view_cone(target: Vector3) -> bool:
	var forward: Vector3 = -_monster.global_transform.basis.z
	if _locomotion != null:
		# Le cône suit la tête, qui peut pivoter très loin.
		forward = (forward + _locomotion.get_look_direction()).normalized()
	var to: Vector3 = target - _monster.global_position
	to.y = 0.0
	forward.y = 0.0
	if to.length_squared() < 1e-4 or forward.length_squared() < 1e-4:
		return true
	var angle: float = rad_to_deg(forward.normalized().angle_to(to.normalized()))
	return angle <= sight_fov_degrees * 0.5


func _light_points_at_me() -> bool:
	var light_pos: Vector3 = _flashlight.global_position
	var center: Vector3 = _monster.global_position + Vector3.UP * body_center_height
	var to: Vector3 = center - light_pos
	var dist: float = to.length()
	if dist > _flashlight.spot_range or dist < 0.01:
		return false
	var aim: Vector3 = -_flashlight.global_transform.basis.z
	# Le corps est large : on tolère un peu plus que le demi-angle du cône.
	var tolerance: float = _flashlight.spot_angle + rad_to_deg(atan2(1.0, dist))
	if rad_to_deg(aim.angle_to(to)) > tolerance:
		return false
	return _line_clear(light_pos, center)


func _line_clear(from: Vector3, to: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = _monster.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_monster.get_rid()]
	if player is CollisionObject3D:
		exclude.append((player as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, to, occlusion_mask, exclude)
	return space.intersect_ray(query).is_empty()
