class_name PMViewerCamera
extends Camera3D
## Caméra orbitale de la visionneuse : glisser (clic gauche ou droit) pour tourner, molette pour
## zoomer ; suit doucement le monstre ; lampe torche (SpotLight3D) ; secousses des pas lourds.

var target: Vector3 = Vector3(0.0, 0.9, 0.0)
var yaw: float = 0.0
var pitch: float = -0.18
var distance: float = 5.0
var flashlight: SpotLight3D

var _focus: Vector3 = Vector3(0.0, 0.9, 0.0)
var _shake: float = 0.0
var _time: float = 0.0
var _dragging: bool = false


func _ready() -> void:
	fov = 62.0
	near = 0.05
	flashlight = SpotLight3D.new()
	flashlight.name = &"Flashlight"
	flashlight.spot_angle = 21.0
	flashlight.spot_attenuation = 0.8
	flashlight.spot_range = 18.0
	flashlight.light_energy = 7.0
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.shadow_enabled = true
	flashlight.position = Vector3(0.18, -0.12, 0.0)
	flashlight.visible = false
	add_child(flashlight)


func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			distance = maxf(distance * 0.9, 1.2)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			distance = minf(distance * 1.1, 11.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event
		yaw -= mm.relative.x * 0.006
		pitch = clampf(pitch - mm.relative.y * 0.005, -1.35, 0.6)


func _process(delta: float) -> void:
	_time += delta
	_focus = _focus.lerp(target, minf(delta * 3.0, 1.0))
	var dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	var pos: Vector3 = _focus + dir * distance
	# Reste dans la pièce.
	var half: float = PMViewerRoom.SIZE * 0.5 - 0.3
	pos = Vector3(clampf(pos.x, -half, half), clampf(pos.y, 0.25, PMViewerRoom.HEIGHT - 0.25), clampf(pos.z, -half, half))
	_shake = maxf(_shake - delta * 2.5, 0.0)
	var shake := Vector3(sin(_time * 53.0), sin(_time * 61.0 + 1.0), 0.0) * _shake * 0.06
	global_position = pos + shake
	if pos.distance_to(_focus) > 0.05:
		look_at(_focus, Vector3.UP)
