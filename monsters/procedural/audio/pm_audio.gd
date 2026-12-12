class_name PMAudio
extends Node3D
## Voix d'un monstre procédural : banque PMVoice synthétisée sur un fil de travail, souffle en
## boucle, vocalises au hasard (selon l'excitation et les combos), pas, cri, imitation des autres.

signal vocalized(kind: StringName, stream: AudioStream)

var p: PMPhenotype
var bank: Dictionary = {}
var muted: bool = false
## Où parle la voix (bouche sur le corps pour un ventriloque) ; sinon la tête.
var voice_anchor: Callable
## Essaim : les cousins empruntent la banque du chef au lieu de synthétiser la leur.
var bank_source: PMAudio = null

var _task: int = -1
var _pending: Dictionary = {}
var _breath: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var _click: AudioStreamPlayer3D
var _steps: Array[AudioStreamPlayer3D] = []
var _step_i: int = 0
var _rng := RandomNumberGenerator.new()
var _timer: float = 2.0
var _excitement: float = 0.0
var _speaking_left: float = 0.0


func setup(phen: PMPhenotype, shared_bank: Dictionary = {}) -> void:
	p = phen
	_rng.seed = hash("pm_audio:%d" % p.genome.seed_id)
	var size_unit: float = clampf(p.body_size(), 0.6, 3.0)
	_breath = _player(&"Breath", size_unit * 2.0, 14.0, -12.0)
	_voice = _player(&"Voice", size_unit * 4.0, 40.0, -2.0)
	_click = _player(&"Click", size_unit * 2.5, 22.0, -8.0)
	for i: int in 4:
		_steps.append(_player(StringName("Step%d" % i), size_unit * 3.0, 30.0, -6.0))
	if not shared_bank.is_empty():
		_apply_bank(shared_bank)


func _build_bank(phen: PMPhenotype) -> void:
	_pending = PMVoice.build_bank(phen)


func _player(player_name: StringName, unit: float, max_dist: float, volume: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.name = player_name
	a.unit_size = unit
	a.max_distance = max_dist
	a.volume_db = volume
	if AudioServer.get_bus_index(&"SFX") >= 0:
		a.bus = &"SFX"
	add_child(a)
	return a


func _apply_bank(b: Dictionary) -> void:
	bank = b
	if bank.has(&"breath") and not muted:
		_breath.stream = bank[&"breath"]
		_breath.pitch_scale = _rng.randf_range(0.95, 1.05)
		_breath.play()


func is_ready() -> bool:
	return not bank.is_empty()


func set_muted(value: bool) -> void:
	muted = value
	if muted:
		for c: Node in get_children():
			(c as AudioStreamPlayer3D).stop()
	elif bank.has(&"breath"):
		_breath.stream = bank[&"breath"]
		_breath.play()


func set_excitement(value: float) -> void:
	_excitement = value
	if _breath != null:
		_breath.pitch_scale = 1.0 + value * 0.35


## Temps de parole restant (animation des mâchoires / bouches).
func speaking() -> float:
	return clampf(_speaking_left * 2.0, 0.0, 1.0)


func play(kind: StringName, pitch: float = 1.0) -> void:
	if muted or not bank.has(kind):
		return
	var stream: AudioStream = bank[kind]
	var player: AudioStreamPlayer3D = _click if kind == &"click" or kind == &"chitter" else _voice
	player.stream = stream
	player.pitch_scale = pitch * _rng.randf_range(0.92, 1.08)
	if player == _voice and voice_anchor.is_valid():
		player.global_position = voice_anchor.call()
	player.play()
	if player == _voice:
		_speaking_left = stream.get_length() / player.pitch_scale
	vocalized.emit(kind, stream)


## Imitateur : rejoue la voix d'un autre, un peu déformée.
func play_foreign(stream: AudioStream, pitch: float) -> void:
	if muted or stream == null:
		return
	_voice.stream = stream
	_voice.pitch_scale = pitch
	_voice.play()
	_speaking_left = stream.get_length() / pitch


func play_step(world_pos: Vector3, weight: float, dragged: bool) -> void:
	if muted or bank.is_empty():
		return
	var kind: StringName = &"slither" if dragged and bank.has(&"slither") else (&"step" if _step_i % 2 == 0 else &"step2")
	var player: AudioStreamPlayer3D = _steps[_step_i % _steps.size()]
	_step_i += 1
	player.global_position = world_pos
	player.stream = bank[kind]
	player.volume_db = lerpf(-20.0, -2.0, clampf(weight, 0.0, 1.0))
	player.pitch_scale = _rng.randf_range(0.85, 1.15)
	player.play()


func _process(delta: float) -> void:
	if bank.is_empty() and _task < 0:
		if bank_source != null and is_instance_valid(bank_source):
			if bank_source.is_ready():
				_apply_bank(bank_source.bank)
		else:
			_task = WorkerThreadPool.add_task(_build_bank.bind(p), false, "Voix de monstre procédural")
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_apply_bank(_pending)
		_pending = {}
	_speaking_left = maxf(_speaking_left - delta, 0.0)
	if bank.is_empty() or muted:
		return
	_timer -= delta * (1.0 + _excitement * 2.0)
	if _timer > 0.0:
		return
	_timer = _rng.randf_range(2.5, 7.0)
	var roll: float = _rng.randf()
	if bank.has(&"giggle") and roll < 0.4:
		play(&"giggle")
	elif bank.has(&"whisper") and roll < 0.55:
		play(&"whisper")
	elif bank.has(&"chitter") and roll < 0.7:
		play(&"chitter")
	elif roll < 0.8:
		play(&"click")
	else:
		play(&"growl" if _rng.randf() < 0.5 else &"growl2")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
