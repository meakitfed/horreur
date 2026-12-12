class_name VanIntro
extends Node3D
## Début de partie : les joueurs attendent dans une camionnette fermée qui « roule » (secousses de la
## vue, moteur, lampadaires qui défilent derrière les hublots) pendant que le monde se génère.
## La radio grésille et diffuse le message de mission s'il existe (voir MISSION_PATHS).
## Hors du monde (ORIGIN, loin sous le terrain) et identique sur toutes les machines : chaque joueur y
## est placé par sa machine, les autres le voient via leur état réseau habituel.
## Qui décide du départ : main.gd (monde prêt partout + message fini) appelle leave().
## Aléatoire local (secousses, vacillement) : purement cosmétique, sans lien avec le monde.

signal radio_finished

## Position de la camionnette : sous le terrain (relief entre -20 et +25 m), au-dessus de la cachette
## des joueurs distants pas encore synchronisés (-500 m).
const ORIGIN := Vector3(0.0, -200.0, 0.0)
## Enregistrement de la mission, facultatif, joué dans la radio (bus « Radio » : passe-bande +
## distorsion). Le premier qui existe est pris. Format conseillé : Ogg Vorbis mono, 44,1 kHz.
const MISSION_PATHS: Array[String] = [
	"res://assets/audio/radio/mission.ogg",
	"res://assets/audio/radio/mission.wav",
	"res://assets/audio/radio/mission.mp3",
]
## Grésillement seul avant le message (s).
const RADIO_DELAY: float = 3.0
const FADE_IN: float = 0.8
const FADE_OUT: float = 1.4
const BLACK_HOLD: float = 0.4
const FADE_BACK: float = 1.0
const STATIC_DB: float = -14.0
const STATIC_DUCKED_DB: float = -24.0

## Faux : pas de message de mission (tests : il dure ≈ 1 min de temps réel et bloquerait le départ).
static var mission_enabled: bool = true

var interior: VanInterior
## Vrai quand le message de la radio est fini (ou s'il n'y en a pas).
var radio_done: bool = true
var leaving: bool = false

var _engine: AudioStreamPlayer
var _static: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var _fade: ColorRect
var _rng := RandomNumberGenerator.new()
var _t: float = 0.0
var _bump: float = 0.0
var _bump_vel: float = 0.0
var _bump_timer: float = 1.0
var _dropout: float = 0.0
var _flicker_timer: float = 2.0
var _sweep: float = -1.0
var _sweep_timer: float = 3.0
var _shake: float = 1.0
var _camera: Camera3D


func _ready() -> void:
	_rng.seed = 4242
	position = ORIGIN
	interior = VanInterior.new()
	interior.name = &"Interior"
	add_child(interior)
	var dressing := VanDressing.new()
	dressing.name = &"Dressing"
	dressing.interior = interior
	add_child(dressing)
	_build_audio()
	_build_fade()


func _exit_tree() -> void:
	_reset_camera()


## Place le joueur local à sa place (index dans la liste des joueurs), à l'abri du monde.
func board(player: Node3D, index: int) -> void:
	player.global_position = to_global(interior.spot(index))
	player.rotation = Vector3.ZERO  # Face à la cabine et à la radio.
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	IndoorAudio.set_player_indoor(player, true)


## Fin du trajet : fondu au noir et arrêt du moteur, on_black() (placement au point d'apparition)
## dans le noir, puis retour de l'image ; la camionnette disparaît.
func leave(on_black: Callable) -> void:
	if leaving:
		return
	leaving = true
	var tw := create_tween().set_parallel()
	tw.tween_property(_fade, ^"color:a", 1.0, FADE_OUT)
	tw.tween_property(_engine, ^"pitch_scale", 0.4, FADE_OUT).set_ease(Tween.EASE_IN)
	tw.tween_property(_engine, ^"volume_db", -50.0, FADE_OUT).set_ease(Tween.EASE_IN)
	tw.tween_property(_static, ^"volume_db", -50.0, FADE_OUT)
	tw.tween_property(self, ^"_shake", 0.0, FADE_OUT)
	await tw.finished
	_reset_camera()
	set_process(false)
	_engine.stop()
	_static.stop()
	_voice.stop()
	interior.queue_free()
	on_black.call()
	await get_tree().create_timer(BLACK_HOLD).timeout
	var back := create_tween()
	back.tween_property(_fade, ^"color:a", 0.0, FADE_BACK)
	await back.finished
	queue_free()


## Enregistrement de la mission s'il existe (null sinon).
static func mission_stream() -> AudioStream:
	if not mission_enabled:
		return null
	for path: String in MISSION_PATHS:
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


func _build_audio() -> void:
	_engine = AudioStreamPlayer.new()
	_engine.name = &"Engine"
	_engine.stream = VanSounds.engine()
	_engine.volume_db = -3.0
	_engine.bus = &"Ambience"
	add_child(_engine)
	_engine.play()
	var radio_bus: StringName = &"Radio" if AudioServer.get_bus_index(&"Radio") >= 0 else &"Master"
	_static = AudioStreamPlayer3D.new()
	_static.name = &"Static"
	_static.stream = VanSounds.radio_static()
	_static.volume_db = STATIC_DB
	_static.unit_size = 2.0
	_static.bus = radio_bus
	interior.radio.add_child(_static)
	_static.play()
	_voice = AudioStreamPlayer3D.new()
	_voice.name = &"Voice"
	_voice.unit_size = 3.0
	_voice.bus = radio_bus
	interior.radio.add_child(_voice)
	var mission: AudioStream = mission_stream()
	if mission != null:
		radio_done = false
		_voice.stream = mission
		_voice.finished.connect(_on_mission_finished)
		get_tree().create_timer(RADIO_DELAY).timeout.connect(_start_mission)


func _start_mission() -> void:
	if leaving or not is_inside_tree():
		return
	_static.volume_db = STATIC_DUCKED_DB
	_voice.play()


func _on_mission_finished() -> void:
	_static.volume_db = STATIC_DB
	radio_done = true
	radio_finished.emit()


func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.name = &"Fade"
	layer.layer = 50
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	create_tween().tween_property(_fade, ^"color:a", 0.0, FADE_IN)


# --------------------------------------------------------------------------- conduite

func _process(delta: float) -> void:
	_t += delta
	_update_bumps(delta)
	_update_camera()
	_update_lamp(delta)
	_update_street(delta)
	_engine.pitch_scale = 1.0 + 0.04 * sin(_t * 0.31) + 0.02 * sin(_t * 0.83) - _bump * 0.03
	var speaking: bool = _voice.playing
	interior.radio_light.light_energy = (0.4 if speaking else 0.25) * (0.9 + 0.1 * sin(_t * 37.0))


## Cahots : impulsions aléatoires sur un ressort amorti (suspension).
func _update_bumps(delta: float) -> void:
	_bump_timer -= delta
	if _bump_timer <= 0.0:
		_bump_timer = _rng.randf_range(1.2, 4.5)
		_bump_vel += _rng.randf_range(0.6, 1.6) * (1.0 if _rng.randf() < 0.7 else 2.2)
		if _rng.randf() < 0.5:
			_dropout = _rng.randf_range(0.05, 0.15)  # Faux contact au choc.
	var acc: float = -90.0 * _bump - 7.0 * _bump_vel
	_bump_vel += acc * delta
	_bump += _bump_vel * delta
	interior.lamp_pivot.rotation = Vector3(_bump * 0.25 + 0.03 * sin(_t * 1.3), 0.0, 0.02 * sin(_t * 0.9))


## Secousses de la vue : vibration du moteur, tangage lent, cahots. Via les décalages de la caméra
## (h_offset, v_offset) et son roulis, que le joueur ne pilote pas.
func _update_camera() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != _camera:
		_reset_camera()
		_camera = cam
	if _camera == null:
		return
	var vib: float = 0.0025 * sin(_t * 47.0) + 0.0015 * sin(_t * 31.0 + 1.3)
	_camera.v_offset = (vib + 0.006 * sin(_t * 1.7) * sin(_t * 0.63) + _bump * 0.025) * _shake
	_camera.h_offset = (0.002 * sin(_t * 23.0 + 1.0) + 0.004 * sin(_t * 0.7)) * _shake
	_camera.rotation.z = (0.005 * sin(_t * 0.9) + 0.002 * sin(_t * 2.3) + _bump * 0.012) * _shake


func _reset_camera() -> void:
	if _camera != null and is_instance_valid(_camera):
		_camera.v_offset = 0.0
		_camera.h_offset = 0.0
		_camera.rotation.z = 0.0
	_camera = null


## Plafonnier : léger vacillement permanent, coupures brèves de temps en temps et aux cahots.
func _update_lamp(delta: float) -> void:
	_flicker_timer -= delta
	if _flicker_timer <= 0.0:
		_flicker_timer = _rng.randf_range(2.0, 9.0)
		_dropout = _rng.randf_range(0.04, 0.25)
	var k: float = 0.85 + 0.1 * sin(_t * 13.0) * sin(_t * 7.3) + 0.05 * sin(_t * 61.0)
	if _dropout > 0.0:
		_dropout -= delta
		k = 0.08 if fmod(_dropout, 0.06) < 0.03 else 0.35
	interior.lamp.light_energy = 0.9 * k
	interior.lamp_bulb.emission_energy_multiplier = 2.0 * k


## Lampadaires : une lueur froide passe derrière les hublots à intervalles irréguliers.
func _update_street(delta: float) -> void:
	_sweep_timer -= delta
	if _sweep_timer <= 0.0 and _sweep < 0.0:
		_sweep = 0.0
		_sweep_timer = _rng.randf_range(3.0, 11.0)
	var glow: float = 0.0
	if _sweep >= 0.0:
		_sweep += delta / 0.9
		glow = sin(clampf(_sweep, 0.0, 1.0) * PI)
		if _sweep >= 1.0:
			_sweep = -1.0
	interior.street_light.light_energy = 0.7 * glow
	interior.window_glass.emission_energy_multiplier = 0.02 + 1.5 * glow
