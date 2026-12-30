class_name MonsterAttack
extends Node
## Séquence de saisie, entièrement gérée ici :
## 1. bascule sur la caméra de la créature, placée aux yeux du joueur et arrachée vers elle ;
## 2. la tête se projette jusqu'à remplir l'écran, mâchoire désarticulée, les doigts entrent dans le cadre ;
## 3. secousse, cri, éclair rouge, fondu au noir ;
## 4. signal `caught` (le Monster le relaie en `player_caught`). L'écran reste noir.
## Avec `auto_release`, la vue est rendue au joueur après `release_delay` secondes (sinon appeler `release()`).
## Réseau : la caméra, l'écran noir et le gel ne concernent que la victime sur sa machine
## (joueur sans is_local_player(), ou qui répond vrai). Pour une victime distante, seule l'animation
## de la créature est jouée ici ; MonsterNetSync rejoue la séquence complète chez la victime.

## La saisie commence (victime : player).
signal started(player: Node3D)
signal caught(player: Node3D)
signal released

## Fige le déplacement et la souris du joueur pendant la séquence (rétabli par release()).
@export var freeze_player: bool = true
@export var auto_release: bool = true
@export var release_delay: float = 2.5
@export var shake_strength: float = 0.05
@export var fade_in_time: float = 1.2

const YANK_TIME: float = 0.22
const FADE_START: float = 1.1
const CAUGHT_TIME: float = 1.75

var active: bool = false
var waiting_release: bool = false

var _camera: Camera3D
var _layer: CanvasLayer
var _black: ColorRect
var _red: ColorRect
var _player: Node3D
var _locomotion: MonsterLocomotion
var _audio: MonsterAudio
var _previous_camera: Camera3D
var _start_xf: Transform3D
var _start_fov: float = 72.0
var _t: float = 0.0
var _emitted: bool = false
## Mise en scène (caméra, écran) : vrai si la victime est le joueur de cette machine.
var _present: bool = true
var _release_timer: float = 0.0
var _frozen_physics: bool = false
var _frozen_input: bool = false
var _frozen_process_input: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_camera = Camera3D.new()
	_camera.name = &"AttackCamera"
	_camera.top_level = true
	_camera.near = 0.02
	_camera.far = 200.0
	add_child(_camera)
	_layer = CanvasLayer.new()
	_layer.name = &"AttackOverlay"
	_layer.layer = 90
	add_child(_layer)
	_red = _make_rect(Color(0.45, 0.0, 0.0, 0.0))
	_black = _make_rect(Color(0.0, 0.0, 0.0, 0.0))
	set_process(false)


func start(player: Node3D, eye_position: Vector3, locomotion: MonsterLocomotion, audio: MonsterAudio) -> void:
	if active:
		return
	active = true
	waiting_release = false
	_emitted = false
	_t = 0.0
	_player = player
	_locomotion = locomotion
	_audio = audio
	_present = not player.has_method(&"is_local_player") or bool(player.call(&"is_local_player"))
	_previous_camera = get_viewport().get_camera_3d()
	var head: Vector3 = locomotion.get_eye_position()
	if _previous_camera != null:
		_start_xf = _previous_camera.global_transform
		_start_fov = _previous_camera.fov
	else:
		_start_xf = Transform3D(Basis(), eye_position)
		_start_fov = 72.0
	_start_xf = _looking(_start_xf.origin, head, 0.0)
	_camera.global_transform = _start_xf
	_camera.fov = _start_fov
	if _present:
		_camera.make_current()
		if freeze_player:
			_freeze(true)
	locomotion.look_mode = MonsterLocomotion.Look.LOCK
	locomotion.has_look_target = true
	locomotion.jaw_target = 1.35
	locomotion.tremble = 1.0
	locomotion.twitch(1.0)
	if _present:
		audio.play_attack()
	audio.play_scream()
	set_process(true)
	player.tree_exiting.connect(release, CONNECT_ONE_SHOT)  # Victime partie (déconnexion) : la saisie s'arrête là.
	started.emit(player)


## Rend la vue et le contrôle au joueur, puis fondu depuis le noir.
func release() -> void:
	if not active:
		return
	active = false
	waiting_release = false
	set_process(false)
	if is_instance_valid(_player) and _player.tree_exiting.is_connected(release):
		_player.tree_exiting.disconnect(release)
	if _present:
		if is_instance_valid(_previous_camera) and _previous_camera.is_inside_tree():
			_previous_camera.make_current()
		else:
			_camera.clear_current(true)
		if freeze_player:
			_freeze(false)
	if _locomotion != null:
		_locomotion.lunge_amount = 0.0
		_locomotion.grab_amount = 0.0
	_red.color.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(_black, ^"color:a", 0.0, fade_in_time)
	released.emit()


func _process(delta: float) -> void:
	_t += delta
	var head: Vector3 = _locomotion.get_eye_position()

	# Arrachement : la caméra est tirée vers la créature, la tête se projette.
	var yank: float = smoothstep(0.0, YANK_TIME, _t)
	var pull: Vector3 = (head - _start_xf.origin).normalized() * 0.55 * yank
	var base_pos: Vector3 = _start_xf.origin + pull + Vector3.DOWN * 0.25 * yank
	var to_head: Vector3 = (head - base_pos).normalized()
	_locomotion.look_target = base_pos
	_locomotion.lunge_target = base_pos + (head - base_pos).normalized() * 0.32
	_locomotion.lunge_amount = lerpf(0.0, 0.97, smoothstep(0.05, 0.6, _t))
	_locomotion.grab_target = base_pos + to_head * 0.25
	_locomotion.grab_amount = smoothstep(0.0, 0.5, _t)

	var shake: float = shake_strength * (1.0 if _t < CAUGHT_TIME else 0.0) * (0.6 + 0.4 * sin(_t * 9.0))
	var jitter := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * shake
	var roll: float = 0.35 * yank + sin(_t * 23.0) * 0.06 * shake / maxf(shake_strength, 0.001)
	_camera.global_transform = _looking(base_pos + jitter, head + jitter * 2.0, roll)
	_camera.fov = lerpf(_start_fov, 48.0, smoothstep(0.1, 1.4, _t))

	if not _present:
		_red.color.a = 0.0
		_black.color.a = 0.0
	else:
		_red.color.a = 0.28 * maxf(0.0, sin(_t * 14.0)) * smoothstep(0.15, 0.4, _t) * (1.0 - smoothstep(1.2, 1.6, _t))
		_black.color.a = smoothstep(FADE_START, CAUGHT_TIME - 0.05, _t)

	if not _emitted and _t >= CAUGHT_TIME:
		_emitted = true
		_black.color.a = 1.0 if _present else 0.0
		waiting_release = true
		_release_timer = release_delay
		caught.emit(_player)
	if waiting_release and auto_release:
		_release_timer -= delta
		if _release_timer <= 0.0:
			release()


func _looking(origin: Vector3, target: Vector3, roll: float) -> Transform3D:
	var dir: Vector3 = target - origin
	if dir.length_squared() < 1e-6:
		dir = Vector3.FORWARD
	var basis := Basis.looking_at(dir.normalized(), Vector3.UP)
	basis = basis.rotated(dir.normalized(), roll)
	return Transform3D(basis, origin)


func _freeze(frozen: bool) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if frozen:
		_frozen_physics = _player.is_physics_processing()
		_frozen_input = _player.is_processing_unhandled_input()
		_frozen_process_input = _player.is_processing_input()
		_player.set_physics_process(false)
		_player.set_process_unhandled_input(false)
		_player.set_process_input(false)
		if _player is CharacterBody3D:
			(_player as CharacterBody3D).velocity = Vector3.ZERO
	else:
		_player.set_physics_process(_frozen_physics)
		_player.set_process_unhandled_input(_frozen_input)
		_player.set_process_input(_frozen_process_input)


func _make_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(rect)
	return rect
