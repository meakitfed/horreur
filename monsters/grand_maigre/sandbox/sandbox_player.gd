extends CharacterBody3D
## Joueur minimal du bac à sable (le vrai joueur peut le remplacer via MonsterSandbox.player_scene).
## Utilise les actions du projet si elles existent (move_*, sprint, crouch, flashlight),
## sinon les touches physiques WASD / Maj / Ctrl / F.

const WALK: float = 2.4
const SPRINT: float = 4.2
const CROUCH: float = 1.3

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _head: Node3D
var _camera: Camera3D
var _light: SpotLight3D
var _pitch: float = 0.0
var _crouching: bool = false


func _ready() -> void:
	add_to_group(&"player")
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.75
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.875
	add_child(col)
	_head = Node3D.new()
	_head.position.y = 1.63
	add_child(_head)
	_camera = Camera3D.new()
	_camera.fov = 72.0
	_camera.near = 0.04
	_camera.current = true
	_head.add_child(_camera)
	_light = SpotLight3D.new()
	_light.name = &"Flashlight"
	_light.position = Vector3(0.22, -0.22, -0.1)
	_light.light_color = Color(1.0, 0.95, 0.86)
	_light.light_energy = 10.0
	_light.light_volumetric_fog_energy = 1.2
	_light.shadow_enabled = true
	_light.spot_range = 30.0
	_light.spot_angle = 26.0
	_light.spot_angle_attenuation = 1.6
	_camera.add_child(_light)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		rotate_y(-motion.screen_relative.x * 0.0022)
		_pitch = clampf(_pitch - motion.screen_relative.y * 0.0022, -1.5, 1.5)
		_head.rotation.x = _pitch
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.is_pressed():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif _just_pressed(event, &"flashlight", KEY_F):
		_light.visible = not _light.visible


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	var input := Vector2(
		_axis(&"move_right", KEY_D) - _axis(&"move_left", KEY_A),
		_axis(&"move_back", KEY_S) - _axis(&"move_forward", KEY_W))
	_crouching = _held(&"crouch", KEY_CTRL)
	var speed: float = WALK
	if _crouching:
		speed = CROUCH
	elif _held(&"sprint", KEY_SHIFT) and input.y < 0.0:
		speed = SPRINT
	_head.position.y = lerpf(_head.position.y, 1.0 if _crouching else 1.63, clampf(8.0 * delta, 0.0, 1.0))
	var wish: Vector3 = (transform.basis * Vector3(input.x, 0.0, input.y)).normalized() * speed
	velocity.x = lerpf(velocity.x, wish.x, clampf(10.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish.z, clampf(10.0 * delta, 0.0, 1.0))
	move_and_slide()


func _held(action: StringName, key: Key) -> bool:
	if InputMap.has_action(action):
		return Input.is_action_pressed(action)
	return Input.is_physical_key_pressed(key)


func _axis(action: StringName, key: Key) -> float:
	return 1.0 if _held(action, key) else 0.0


func _just_pressed(event: InputEvent, action: StringName, key: Key) -> bool:
	if InputMap.has_action(action):
		return event.is_action_pressed(action)
	if event is InputEventKey:
		var key_event: InputEventKey = event
		return key_event.pressed and not key_event.echo and key_event.physical_keycode == key
	return false
