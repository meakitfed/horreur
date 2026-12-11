extends CharacterBody3D
## Joueur 1re personne : déplacement, accroupi, head bob, lampe torche, bruits de pas.
## Interaction (touche E) : nœud Head/Camera3D/InteractionRay de player.tscn (interaction/).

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
	_current_height = stand_height
	_apply_height(stand_height)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_flashlight.global_transform = _flashlight_anchor.global_transform


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		rotate_y(-motion.screen_relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - motion.screen_relative.y * mouse_sensitivity, deg_to_rad(-88.0), deg_to_rad(88.0))
		_head.rotation.x = _pitch
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"flashlight"):
		_flashlight.visible = not _flashlight.visible
		_click.pitch_scale = 1.0 if _flashlight.visible else 0.85
		_click.play()


func _physics_process(delta: float) -> void:
	_update_crouch(delta)

	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input_dir: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var wish_dir: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var target_speed: float = walk_speed
	if _crouching:
		target_speed = crouch_speed
	elif Input.is_action_pressed(&"sprint") and input_dir.y < 0.0:
		target_speed = sprint_speed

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


func _process(delta: float) -> void:
	# La lampe suit la caméra avec un léger retard, comme tenue à la main.
	var target: Transform3D = _flashlight_anchor.global_transform
	var weight: float = clampf(flashlight_lag * delta, 0.0, 1.0)
	var current: Transform3D = _flashlight.global_transform
	var rot: Quaternion = current.basis.get_rotation_quaternion().slerp(target.basis.get_rotation_quaternion(), weight)
	_flashlight.global_transform = Transform3D(Basis(rot), target.origin)


func set_indoor(indoor: bool) -> void:
	_footsteps.bus = &"SFXIndoor" if indoor else &"SFX"
	_click.bus = _footsteps.bus


func _update_crouch(delta: float) -> void:
	var wants_crouch: bool = Input.is_action_pressed(&"crouch")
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
