class_name MonsterAudio
extends Node3D
## Sons 3D d'un monstre, un emplacement par type : respiration (boucle), cliquetis de gorge, pas,
## râle d'observation, cri de charge. Le son d'attaque est joué « dans la tête » (non spatialisé).
## Chaque monstre fournit ses propres fichiers dans sa scène ; un emplacement vide reste muet.
## Bus : "SFX" s'il existe, sinon "Master".

enum Breath { CALM, HEAVY, SILENT }

@export var bus_name: StringName = &"SFX"
@export var breath_sound: AudioStream
@export var stare_sound: AudioStream
@export var scream_sound: AudioStream
@export var attack_sound: AudioStream
@export var click_sounds: Array[AudioStream] = []
@export var step_sounds: Array[AudioStream] = []
@export_range(-30.0, 12.0) var volume_offset_db: float = 0.0

## Cliquetis par seconde (moyenne), réglé par le cerveau selon l'état.
var click_rate: float = 0.15
## Nombre de cris poussés (MonsterNetSync le recopie pour rejouer les cris chez les autres joueurs).
var scream_count: int = 0

var _rng := RandomNumberGenerator.new()
var _locomotion: MonsterLocomotion
var _breath: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var _clicks: AudioStreamPlayer3D
var _stare: AudioStreamPlayer3D
var _steps: Array[AudioStreamPlayer3D] = []
var _step_index: int = 0
var _attack: AudioStreamPlayer
var _breath_mode: Breath = Breath.CALM
var _click_timer: float = 2.0
var _bus: StringName = &"Master"


func _ready() -> void:
	_rng.randomize()
	_bus = bus_name if AudioServer.get_bus_index(bus_name) >= 0 else &"Master"
	_breath = _make_player(&"Breath", 3.0, 22.0, -6.0)
	_voice = _make_player(&"Voice", 14.0, 90.0, 0.0)
	_clicks = _make_player(&"Clicks", 6.0, 40.0, -4.0)
	_stare = _make_player(&"Stare", 5.0, 35.0, -4.0)
	for i: int in 3:
		var p: AudioStreamPlayer3D = _make_player(StringName("Step%d" % i), 5.0, 40.0, -3.0)
		_steps.append(p)
	_attack = AudioStreamPlayer.new()
	_attack.name = &"AttackVoice"
	_attack.bus = _bus
	_attack.stream = attack_sound
	_attack.volume_db = 2.0 + volume_offset_db
	add_child(_attack)
	_breath.stream = breath_sound
	_breath.finished.connect(_on_breath_finished)
	_stare.stream = stare_sound
	_stare.finished.connect(_on_stare_finished)
	_on_breath_finished()


## Respiration, voix et cliquetis suivent la tête de la créature.
func set_locomotion(locomotion: MonsterLocomotion) -> void:
	_locomotion = locomotion


func set_breath(mode: Breath) -> void:
	_breath_mode = mode
	if mode == Breath.SILENT:
		_breath.stop()
	elif not _breath.playing:
		_on_breath_finished()


func play_step(world_position: Vector3, is_hand: bool, strength: float) -> void:
	if step_sounds.is_empty():
		return
	var p: AudioStreamPlayer3D = _steps[_step_index]
	_step_index = (_step_index + 1) % _steps.size()
	p.global_position = world_position
	p.stream = step_sounds[_rng.randi() % step_sounds.size()]
	p.pitch_scale = _rng.randf_range(0.85, 1.1) * (1.15 if is_hand else 0.95)
	p.volume_db = lerpf(-14.0, 0.0, clampf(strength, 0.0, 1.0)) + volume_offset_db - (3.0 if is_hand else 0.0)
	p.play()


func play_click() -> void:
	if click_sounds.is_empty():
		return
	_clicks.stream = click_sounds[_rng.randi() % click_sounds.size()]
	_clicks.pitch_scale = _rng.randf_range(0.85, 1.15)
	_clicks.play()


func get_breath() -> Breath:
	return _breath_mode


func is_staring() -> bool:
	return _stare != null and _stare.playing


func play_scream() -> void:
	scream_count += 1
	if scream_sound == null:
		return
	_voice.stream = scream_sound
	_voice.pitch_scale = _rng.randf_range(0.92, 1.05)
	_voice.volume_db = 3.0 + volume_offset_db
	_voice.play()


func play_attack() -> void:
	if attack_sound == null:
		return
	_attack.pitch_scale = _rng.randf_range(0.95, 1.05)
	_attack.play()


func set_staring(active: bool) -> void:
	if active and not _stare.playing and stare_sound != null:
		_stare.play()
	elif not active:
		_stare.stop()


func stop_all() -> void:
	for child: Node in get_children():
		if child is AudioStreamPlayer3D:
			(child as AudioStreamPlayer3D).stop()
	if _attack != null:
		_attack.stop()


func _exit_tree() -> void:
	stop_all()


func _process(delta: float) -> void:
	if _locomotion != null:
		var mouth: Vector3 = _locomotion.get_eye_position()
		_breath.global_position = mouth
		_voice.global_position = mouth
		_clicks.global_position = mouth
		_stare.global_position = mouth
	_click_timer -= delta
	if _click_timer <= 0.0:
		if click_rate > 0.0:
			play_click()
			_click_timer = _rng.randf_range(0.4, 1.6) / click_rate
		else:
			_click_timer = 1.0


func _make_player(player_name: StringName, unit: float, max_dist: float, volume: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = player_name
	p.bus = _bus
	p.unit_size = unit
	p.max_distance = max_dist
	p.volume_db = volume + volume_offset_db
	p.attenuation_filter_cutoff_hz = 3500.0
	p.attenuation_filter_db = -18.0
	add_child(p)
	return p


func _on_breath_finished() -> void:
	if _breath_mode == Breath.SILENT or breath_sound == null:
		return
	var heavy: bool = _breath_mode == Breath.HEAVY
	_breath.pitch_scale = _rng.randf_range(1.15, 1.35) if heavy else _rng.randf_range(0.8, 0.95)
	_breath.volume_db = (-1.0 if heavy else -7.0) + volume_offset_db
	_breath.play()


func _on_stare_finished() -> void:
	# Boucle irrégulière tant que le cerveau ne l'arrête pas.
	_stare.pitch_scale = _rng.randf_range(0.85, 1.0)
	_stare.play()
