extends CharacterBody3D
## Joueur 1re personne : déplacement, course, saut, accroupi, head bob, lampe torche, bruits de pas,
## salut (touche T). Corps et bras animés : PlayerAvatar (player/character/), personnage choisi
## dans le menu (CharacterChoice).
## Interaction (touche E) : nœud Head/Camera3D/InteractionRay de player.tscn (interaction/), qui
## fait jouer le geste (begin_gesture) avant d'agir.
## Réseau : le joueur appartient au pair qui en a l'autorité (nom du nœud = id du pair).
## Le joueur local lit les entrées et envoie son état (_rpc_state) ; chez les autres, il est
## « distant » : pas de caméra ni d'entrées, position interpolée, pas sonores déduits du mouvement,
## corps (Avatar) visible et animé d'après l'état reçu (CharacterAnimator.STATE_*) et les gestes.

const STEP_SOUNDS: Dictionary[StringName, Array] = {
	&"mud": [
		preload("res://assets/audio/steps/mud02.ogg"),
		preload("res://assets/audio/steps/leaves01.ogg"),
		preload("res://assets/audio/steps/leaves02.ogg"),
	],
	&"wood": [
		preload("res://assets/audio/steps/wood01.ogg"),
		preload("res://assets/audio/steps/wood02.ogg"),
		preload("res://assets/audio/steps/wood03.ogg"),
	],
	&"stone": [
		preload("res://assets/audio/steps/stone01.ogg"),
		preload("res://assets/audio/steps/gravel.ogg"),
	],
}

@export_group("Déplacement")
@export var walk_speed: float = 2.4
@export var sprint_speed: float = 4.2
@export var crouch_speed: float = 1.3
@export var acceleration: float = 10.0
@export var air_control: float = 2.0
@export var jump_velocity: float = 4.0
@export var mouse_sensitivity: float = 0.0022

@export_group("Accroupi")
@export var stand_height: float = 1.75
@export var crouch_height: float = 1.1
@export var crouch_transition_speed: float = 8.0

@export_group("Head bob")
@export var bob_amplitude: float = 0.035

@export_group("Pas")
@export var step_distance_walk: float = 0.62
@export var step_distance_sprint: float = 0.85
@export var step_distance_crouch: float = 0.5

@export_group("Lampe torche")
@export var flashlight_lag: float = 14.0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _pitch: float = 0.0
var _crouching: bool = false
var _current_height: float = 1.75
var _bob_time: float = 0.0
var _step_accum: float = 0.0
var _last_step_index: int = -1
## Faux pendant un menu (pause) : plus de déplacement ni de souris.
var input_enabled: bool = true
## Modulation du corps par la survie (survival/, BodyFX) : vitesse, course.
var move_mul: float = 1.0
var sprint_mul: float = 1.0
var can_sprint: bool = true

var _send_timer: float = 0.0
var _net_pos: Vector3 = Vector3.ZERO
var _net_look := LookStream.new(NetConfig.STATE_RATE)
var _net_height: float = 1.75
var _has_net_state: bool = false
var _net_anim: int = 0

var _avatar: PlayerAvatar
var _char_version: int = -1
var _anim_state: int = CharacterAnimator.STATE_MOVE
var _air_time: float = 0.0
var _jumping: bool = false
var _anim_speed: float = 0.0

@onready var _collision: CollisionShape3D = $Collision
@onready var _capsule: CapsuleShape3D = ($Collision as CollisionShape3D).shape
@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _flashlight: SpotLight3D = $Flashlight
@onready var _flashlight_anchor: Node3D = $Head/Camera3D/FlashlightAnchor
@onready var _footsteps: AudioStreamPlayer3D = $Footsteps
@onready var _click: AudioStreamPlayer = $FlashlightClick
@onready var _ground_ray: RayCast3D = $GroundRay


func _ready() -> void:
	add_to_group(&"player")
	_capsule = _capsule.duplicate()  # Chaque joueur s'accroupit seul (forme partagée par la scène).
	_collision.shape = _capsule
	_current_height = stand_height
	_apply_height(stand_height)
	_flashlight.global_transform = _flashlight_anchor.global_transform
	_net_pos = global_position
	_avatar = PlayerAvatar.new()
	_avatar.name = "Avatar"
	add_child(_avatar)
	_avatar.setup(is_local_player(), _camera, Vector3(walk_speed, sprint_speed, crouch_speed))
	_refresh_character()
	if is_local_player():
		_camera.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		# La lampe du joueur local n'éclaire pas ses propres maillages (bras, ombre du corps).
		_flashlight.light_cull_mask &= ~PlayerAvatar.LOCAL_LAYER
	else:
		_camera.current = false
		var ray: Node = get_node_or_null(^"Head/Camera3D/InteractionRay")
		if ray != null:
			ray.queue_free()


## Vrai pour le joueur contrôlé sur cette machine (toujours vrai en solo).
func is_local_player() -> bool:
	return not is_inside_tree() or is_multiplayer_authority()


func is_flashlight_on() -> bool:
	return _flashlight.visible


func is_crouching() -> bool:
	return _crouching


## Corps du joueur (modèle, animation, bras subjectifs).
func avatar() -> PlayerAvatar:
	return _avatar


## État d'animation courant (CharacterAnimator.STATE_*), celui envoyé aux autres.
func anim_state() -> int:
	return _anim_state


## Action du personnage (HandActionLibrary : door, switch, pickup, wave…) vers un point du monde
## (INF : sans cible), montrée à tous. Renvoie le délai (s) avant que la main n'atteigne sa cible
## (InteractionRay attend ce délai pour agir). Le réseau ne porte que l'id et le point.
func begin_gesture(kind: StringName, point: Vector3 = Vector3.INF) -> float:
	NetPeers.send(self, NetPeers.loaded, &"_rpc_gesture", [kind, point])
	return play_action(kind, point)


## Joue l'action ici seulement (diffusée par ailleurs : travaux de l'hôte, HandJobs).
func play_action(kind: StringName, point: Vector3 = Vector3.INF) -> float:
	return _avatar.act(kind, point, _head.global_position, [get_rid()])


func _refresh_character() -> void:
	_char_version = CharacterChoice.version
	_avatar.set_character(CharacterChoice.of(int(String(name)) if String(name).is_valid_int() else 0, is_local_player()))


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player() or not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		rotate_y(-motion.screen_relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - motion.screen_relative.y * mouse_sensitivity, deg_to_rad(-88.0), deg_to_rad(88.0))
		_head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"flashlight"):
		_flashlight.visible = not _flashlight.visible
		_click.pitch_scale = 1.0 if _flashlight.visible else 0.85
		_click.play()


func _physics_process(delta: float) -> void:
	if not is_local_player():
		_update_remote(delta)
		return
	_update_crouch(delta)

	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif input_enabled and not _crouching and Input.is_action_just_pressed(&"jump"):
		velocity.y = jump_velocity
		_jumping = true
	if input_enabled and Input.is_action_just_pressed(&"wave"):
		begin_gesture(&"wave")

	var input_dir: Vector2 = Vector2.ZERO
	if input_enabled:
		input_dir = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var target_speed: float = walk_speed * move_mul
	if _crouching:
		target_speed = crouch_speed * move_mul
	elif can_sprint and input_enabled and Input.is_action_pressed(&"sprint") and input_dir.y < 0.0:
		target_speed = sprint_speed * move_mul * sprint_mul

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var accel: float = acceleration if is_on_floor() else air_control
	horizontal = horizontal.lerp(wish_dir * target_speed, clampf(accel * delta, 0.0, 1.0))
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	var before: Vector3 = global_position
	move_and_slide()

	var moved: float = Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if is_on_floor() and moved > 0.0005:
		_update_footsteps(moved, target_speed)
		_bob_time += moved
	else:
		_step_accum = minf(_step_accum, 0.3)
	_update_head_bob(delta, moved > 0.0005 and is_on_floor())
	_anim_state = _local_anim_state(delta)
	_send_state(delta)


func _process(delta: float) -> void:
	if _char_version != CharacterChoice.version:
		_refresh_character()
	var horizontal := Vector2(velocity.x, velocity.z).length()
	_anim_speed = lerpf(_anim_speed, horizontal, clampf(10.0 * delta, 0.0, 1.0))
	var state: int = _anim_state if is_local_player() else _net_anim
	_avatar.update(delta, state, _anim_speed, _pitch, _flashlight_anchor.global_basis,
			_bob_time * PI / step_distance_walk, _flashlight.visible)
	# La lampe suit le regard avec un léger retard, depuis la main qui la tient.
	var target := Transform3D(_flashlight_anchor.global_basis, _avatar.light_origin())
	var weight: float = clampf(flashlight_lag * delta, 0.0, 1.0)
	var current: Transform3D = _flashlight.global_transform
	var rot: Quaternion = current.basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), weight)
	_flashlight.global_transform = Transform3D(Basis(rot), target.origin)


## État d'animation du joueur local d'après sa physique.
func _local_anim_state(delta: float) -> int:
	if is_on_floor():
		_air_time = 0.0
		_jumping = false
		return CharacterAnimator.STATE_CROUCH if _crouching else CharacterAnimator.STATE_MOVE
	_air_time += delta
	if _jumping and velocity.y > 0.0:
		return CharacterAnimator.STATE_JUMP
	# Une marche d'escalier ne fait pas « tomber » le personnage.
	if _air_time > 0.2 or _jumping:
		return CharacterAnimator.STATE_FALL
	return _anim_state


func set_indoor(indoor: bool) -> void:
	_footsteps.bus = &"SFXIndoor" if indoor else &"SFX"
	_click.bus = _footsteps.bus


func _update_crouch(delta: float) -> void:
	var wants_crouch: bool = input_enabled and Input.is_action_pressed(&"crouch")
	if wants_crouch:
		_crouching = true
	elif _crouching:
		# Ne se relève que s'il y a la place au-dessus.
		var room: float = stand_height - _current_height
		if room <= 0.01 or not test_move(global_transform, Vector3.UP * room):
			_crouching = false
	var target: float = crouch_height if _crouching else stand_height
	if not is_equal_approx(_current_height, target):
		_current_height = move_toward(_current_height, target, crouch_transition_speed * delta * absf(stand_height - crouch_height))
		_apply_height(_current_height)


func _apply_height(h: float) -> void:
	_capsule.height = h
	_collision.position.y = h * 0.5
	_head.position.y = h - 0.12


func _update_head_bob(delta: float, moving: bool) -> void:
	var target := Vector3.ZERO
	if moving:
		var amp: float = bob_amplitude * (0.6 if _crouching else 1.0)
		# Un creux par pas, balancement latéral sur deux pas.
		var phase: float = _bob_time * PI / step_distance_walk
		target.y = -absf(sin(phase)) * amp
		target.x = sin(phase) * amp * 0.5
	_camera.position = _camera.position.lerp(target, clampf(10.0 * delta, 0.0, 1.0))


func _update_footsteps(moved: float, speed: float) -> void:
	var stride: float = step_distance_walk
	if _crouching:
		stride = step_distance_crouch
	elif speed >= sprint_speed:
		stride = step_distance_sprint
	_step_accum += moved
	if _step_accum < stride:
		return
	_step_accum = 0.0
	var sounds: Array = STEP_SOUNDS.get(_ground_surface(), STEP_SOUNDS[&"mud"])
	var index: int = randi() % sounds.size()
	if sounds.size() > 1 and index == _last_step_index:
		index = (index + 1) % sounds.size()
	_last_step_index = index
	_footsteps.stream = sounds[index]
	_footsteps.pitch_scale = randf_range(0.88, 1.08)
	var volume: float = -4.0
	if _crouching:
		volume = -14.0
	elif speed >= sprint_speed:
		volume = 0.0
	_footsteps.volume_db = volume + randf_range(-1.5, 1.0)
	_footsteps.play()


func _ground_surface() -> StringName:
	if not _ground_ray.is_colliding():
		return &"mud"
	var node: Node = _ground_ray.get_collider() as Node
	# Sol à surfaces multiples (terrain : routes, gravier...) : il répond selon le point.
	if node != null and node.has_method(&"surface_at"):
		return node.call(&"surface_at", _ground_ray.get_collision_point())
	while node != null:
		if node.has_meta(&"surface"):
			var surface: StringName = node.get_meta(&"surface")
			return surface
		node = node.get_parent()
	return &"mud"


# --------------------------------------------------------------------------- réseau

func _send_state(delta: float) -> void:
	_send_timer -= delta
	if _send_timer > 0.0 or NetPeers.loaded.is_empty():
		return
	_send_timer = 1.0 / NetConfig.STATE_RATE
	NetPeers.send(self, NetPeers.loaded, &"_rpc_pose", [global_position, LookStream.pack(rotation.y, _pitch), _current_height, _flashlight.visible, _anim_state])


## État reçu, regard compact (LookStream.pack).
@rpc("authority", "unreliable_ordered")
func _rpc_pose(pos: Vector3, look: int, height: float, light_on: bool, anim: int) -> void:
	var l: Vector2 = LookStream.unpack(look)
	_rpc_state(pos, l.x, l.y, height, light_on, anim)


## Pose et état d'animation (anim : CharacterAnimator.STATE_*), sans aucun os.
func _rpc_state(pos: Vector3, yaw: float, pitch: float, height: float, light_on: bool, anim: int = 0) -> void:
	if not _has_net_state or pos.distance_to(_net_pos) > 6.0:
		global_position = pos  # Première position ou téléportation (nouveau monde).
		_net_look.reset(yaw, pitch)
		_avatar.look.motor.reset(yaw, pitch)
	_has_net_state = true
	_net_pos = pos
	_net_look.push(yaw, pitch)
	_net_height = height
	_flashlight.visible = light_on
	_net_anim = anim


@rpc("authority", "reliable")
func _rpc_gesture(kind: StringName, point: Vector3 = Vector3.INF) -> void:
	play_action(kind, point)


## Joueur distant : rejoint en douceur le dernier état reçu ; sa vitesse (déduite) sert aux portes,
## à l'ouïe des monstres et aux bruits de pas.
func _update_remote(delta: float) -> void:
	if not _has_net_state:
		return
	var before: Vector3 = global_position
	var w: float = 1.0 - exp(-14.0 * delta)
	global_position = global_position.lerp(_net_pos, w)
	_net_look.sample(delta)
	rotation.y = wrapf(_net_look.yaw, -PI, PI)
	_pitch = _net_look.pitch
	_head.rotation.x = _pitch
	if not is_equal_approx(_current_height, _net_height):
		_current_height = lerpf(_current_height, _net_height, w)
		_apply_height(_current_height)
	_crouching = _net_height < stand_height - 0.2
	velocity = (global_position - before) / maxf(delta, 0.0001)
	var moved: float = Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if _ground_ray.is_colliding() and moved > 0.0005:
		var speed: float = moved / maxf(delta, 0.0001)
		_update_footsteps(moved, sprint_speed if speed > (walk_speed + sprint_speed) * 0.5 else walk_speed)
