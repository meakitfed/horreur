class_name CompanionVoice
extends Node3D
## Voix 3D d'un compagnon, d'après CompanionTuning.sounds : prises au hasard, hauteur variable, sons tenus
## (grognement, halètement) faits de prises qui se chevauchent. N'émet aucun bruit de jeu (CompanionBody).

var tuning: CompanionTuning

var _rng := RandomNumberGenerator.new()
var _bus: StringName = &"Master"
var _voice: AudioStreamPlayer3D
## Sons tenus : deux lecteurs qui se relaient.
var _chain: Array[AudioStreamPlayer3D] = []
var _chain_index: int = 0
var _chain_id: StringName = &""
var _chain_hold: float = 0.0
var _chain_next: float = 0.0
var _last_take: Dictionary[StringName, int] = {}
## Prises à venir (délai s), pour un son calé sur un geste.
var _queue_id: StringName = &""
var _queue := PackedFloat32Array()
var _id: StringName = &""
var _time: float = 0.0
var _length: float = 0.0


func setup(p_tuning: CompanionTuning) -> void:
	tuning = p_tuning
	_rng.randomize()
	_bus = tuning.bus if AudioServer.get_bus_index(tuning.bus) >= 0 else &"Master"
	_voice = _make_player(&"Take")
	for i: int in 2:
		_chain.append(_make_player(StringName("Chain%d" % i)))


## Joue un son ; durée (s) de la prise ou de la tenue. at : instants (s) des prises (vide : tout de suite).
func speak(id: StringName, at := PackedFloat32Array()) -> float:
	var s: CompanionSound = tuning.sounds.get(id)
	if s == null or s.streams.is_empty():
		push_warning("CompanionVoice : son inconnu « %s »" % id)
		return 0.0
	if s.hold > 0.0:
		if _chain_id != id:
			_chain_id = id
			_chain_next = 0.0
		_chain_hold = maxf(_chain_hold, s.hold)
		return s.hold
	# Une vraie voix coupe le grognement ou le halètement.
	_stop_chain()
	_queue = at.duplicate()
	_queue_id = id
	return _take(id, s) if at.is_empty() else at[at.size() - 1] + s.streams[0].get_length()


func hush() -> void:
	_voice.stop()
	_queue.clear()
	_id = &""
	_stop_chain()


## Son en cours (&"" : silence).
func speaking() -> StringName:
	if _id != &"" or not _queue.is_empty():
		return _id if _id != &"" else _queue_id
	return _chain_id


## Ouverture de la gueule voulue par la voix, 0..1.
func mouth() -> float:
	if _id != &"" and _length > 0.0:
		var s: CompanionSound = tuning.sounds[_id]
		var rise: float = clampf(_length * 0.15, 0.03, 0.4)
		return s.mouth * smoothstep(0.0, rise, _time) * smoothstep(_length, _length * 0.55, _time)
	if _chain_id != &"":
		var c: CompanionSound = tuning.sounds[_chain_id]
		return c.mouth * clampf(_chain_hold * 4.0, 0.0, 1.0)
	return 0.0


## Longueur de la prise la plus longue d'un son (s).
func take_length(id: StringName) -> float:
	var out: float = 0.0
	var s: CompanionSound = tuning.sounds.get(id)
	if s != null:
		for a: AudioStream in s.streams:
			out = maxf(out, a.get_length())
	return out


func update(delta: float) -> void:
	if _id != &"":
		_time += delta
		if _time >= _length:
			_id = &""
	var due: bool = false
	for i: int in range(_queue.size() - 1, -1, -1):
		_queue[i] -= delta
		if _queue[i] <= 0.0:
			_queue.remove_at(i)
			due = true
	if due:
		_take(_queue_id, tuning.sounds[_queue_id])
	if _chain_id == &"":
		return
	_chain_hold -= delta
	_chain_next -= delta
	if _chain_hold <= 0.0:
		_chain_id = &""  # La dernière prise finit seule.
	elif _chain_next <= 0.0:
		var s: CompanionSound = tuning.sounds[_chain_id]
		_chain_index = 1 - _chain_index
		_chain_next = maxf(_play(_chain[_chain_index], _chain_id, s) - s.overlap, 0.05)


func _exit_tree() -> void:
	if _voice != null:
		hush()


func _take(id: StringName, s: CompanionSound) -> float:
	_id = id
	_time = 0.0
	_length = _play(_voice, id, s)
	return _length


func _play(p: AudioStreamPlayer3D, id: StringName, s: CompanionSound) -> float:
	var k: int = _rng.randi() % s.streams.size()
	if s.streams.size() > 1 and k == _last_take.get(id, -1):
		k = (k + 1) % s.streams.size()
	_last_take[id] = k
	p.stream = s.streams[k]
	p.pitch_scale = _rng.randf_range(s.pitch_min, s.pitch_max)
	p.volume_db = s.volume_db
	p.unit_size = s.unit_size
	p.max_distance = s.max_distance
	if p.is_inside_tree():
		p.play()
	return p.stream.get_length() / p.pitch_scale


func _stop_chain() -> void:
	_chain_id = &""
	_chain_hold = 0.0
	_chain_next = 0.0
	for p: AudioStreamPlayer3D in _chain:
		p.stop()


func _make_player(player_name: StringName) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = player_name
	p.bus = _bus
	p.attenuation_filter_cutoff_hz = 4000.0
	p.attenuation_filter_db = -18.0
	add_child(p)
	return p
