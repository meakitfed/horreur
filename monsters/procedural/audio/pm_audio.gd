class_name PMAudio
extends Node3D
## Voix d'un monstre procédural : banque de variantes (PMVoiceBank) synthétisée sur un fil de travail,
## souffle en boucle (variante changée avec l'humeur), vocalises choisies par PMVoiceDirector selon
## l'humeur du cerveau (sac mélangé : jamais deux fois la même variante de suite), chaque vocalise
## jouée en 2-3 couches avec décalage, hauteur et gain tirés ; pas ; imitation des autres.
## Le nombre de vocalises simultanées, tous monstres confondus, est borné (PMAudioTuning.max_voices).

signal vocalized(kind: StringName, stream: AudioStream)

## Vocalises en cours, tous monstres confondus.
static var active_voices: int = 0

var p: PMPhenotype
var profile: PMVoiceProfile
var tuning: PMAudioTuning
## Catégorie -> Array de PMVoiceVariant.
var bank: Dictionary = {}
var muted: bool = false
## Où parle la voix (bouche sur le corps pour un ventriloque) ; sinon la tête.
var voice_anchor: Callable
## Essaim : les cousins empruntent la banque du chef au lieu de synthétiser la leur.
var bank_source: PMAudio = null
var director := PMVoiceDirector.new()

var _task: int = -1
var _pending: Dictionary = {}
var _counts: Dictionary = {}
var _breath: AudioStreamPlayer3D
var _layers: Array[AudioStreamPlayer3D] = []
var _steps: Array[AudioStreamPlayer3D] = []
var _step_i: int = 0
var _rng := RandomNumberGenerator.new()
var _excitement: float = 0.0
var _speaking_left: float = 0.0
## Couches en attente de leur décalage : [délai restant, lecteur].
var _delayed: Array = []
var _counted: bool = false
var _voice_left: float = 0.0


func setup(phen: PMPhenotype, shared_bank: Dictionary = {}) -> void:
	p = phen
	tuning = PMVoiceBank.tuning()
	profile = PMVoiceProfiles.for_phenotype(p)
	_rng.seed = hash("pm_audio:%d" % p.genome.seed_id)
	director.setup(hash("pm_voice_director:%d" % p.genome.seed_id), tuning, profile.category_bias)
	var size_unit: float = clampf(p.body_size(), 0.6, 3.0)
	_breath = _player(&"Breath", size_unit * 2.0, tuning.breath_distance, tuning.breath_volume_db)
	for i: int in maxi(tuning.layers_max, 1):
		_layers.append(_player(StringName("Voice%d" % i), size_unit * 4.0, tuning.voice_distance, tuning.voice_volume_db))
	for i: int in 4:
		_steps.append(_player(StringName("Step%d" % i), size_unit * 3.0, tuning.step_distance, -6.0))
	if not shared_bank.is_empty():
		_apply_bank(shared_bank)


func _build_bank(phen: PMPhenotype, prof: PMVoiceProfile) -> void:
	_pending = PMVoiceBank.build(phen, prof)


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
	_counts = PMVoiceBank.counts(bank)
	_start_breath()


## Souffle en boucle : variante suivante du sac (au départ et à chaque changement d'humeur).
func _start_breath() -> void:
	if muted or not bank.has(&"breath"):
		return
	var v: PMVoiceVariant = _next(&"breath")
	_breath.stream = v.stems[0]
	_breath.pitch_scale = (1.0 + _excitement * 0.35) * _rng.randf_range(0.95, 1.05)
	_breath.play()


func _next(kind: StringName) -> PMVoiceVariant:
	var arr: Array = bank[kind]
	return arr[director.next_index(kind, arr.size())] as PMVoiceVariant


func is_ready() -> bool:
	return not bank.is_empty()


func set_muted(value: bool) -> void:
	muted = value
	if muted:
		_delayed.clear()
		for c: Node in get_children():
			(c as AudioStreamPlayer3D).stop()
		_release_voice()
	else:
		_start_breath()


func set_excitement(value: float) -> void:
	_excitement = value
	if _breath != null:
		_breath.pitch_scale = 1.0 + value * 0.35


## Humeur (PMVoiceMood, depuis l'état du cerveau) : choisit les catégories et le rythme.
func set_mood(mood: StringName) -> void:
	if director.set_mood(mood) and is_ready():
		_start_breath()


## Temps de parole restant (animation des mâchoires / bouches).
func speaking() -> float:
	return clampf(_speaking_left * 2.0, 0.0, 1.0)


## Joue une vocalise de la catégorie (variante suivante du sac), toujours (gestes, attaques).
func play(kind: StringName, pitch: float = 1.0) -> void:
	if kind == &"growl2":
		kind = &"growl"  # ancien nom
	if muted or not bank.has(kind):
		return
	_play_variant(kind, _next(kind), pitch)


func _play_variant(kind: StringName, v: PMVoiceVariant, pitch: float) -> void:
	var click_like: bool = kind == &"click" or kind == &"chitter"
	var dist: float = tuning.click_distance if click_like else tuning.voice_distance
	var vol: float = tuning.click_volume_db if click_like else tuning.voice_volume_db
	var j: float = tuning.play_pitch_jitter
	var base_pitch: float = pitch * v.pitch * (1.0 + _rng.randf_range(-j, j))
	# Couches : la principale + un sous-ensemble mélangé des autres.
	var order: Array[int] = [0]
	var others: Array[int] = []
	for s: int in range(1, v.stems.size()):
		others.append(s)
	for i: int in range(others.size() - 1, 0, -1):
		var k: int = _rng.randi_range(0, i)
		var tmp: int = others[i]
		others[i] = others[k]
		others[k] = tmp
	var hi: int = mini(mini(tuning.layers_max, v.stems.size()), _layers.size())
	var want: int = _rng.randi_range(mini(tuning.layers_min, hi), hi)
	for s: int in others:
		if order.size() >= want:
			break
		order.append(s)
	_delayed.clear()
	var anchor: Vector3 = voice_anchor.call() if voice_anchor.is_valid() else global_position
	var longest: float = 0.0
	for slot: int in order.size():
		var s: int = order[slot]
		var pl: AudioStreamPlayer3D = _layers[slot]
		pl.stop()
		pl.stream = v.stems[s]
		pl.max_distance = dist
		pl.volume_db = vol + linear_to_db(maxf(v.gains[s], 0.001)) \
				+ _rng.randf_range(-tuning.play_gain_jitter_db, tuning.play_gain_jitter_db)
		pl.pitch_scale = base_pitch * (1.0 + _rng.randf_range(-j, j) * 0.5) if slot > 0 else base_pitch
		pl.global_position = anchor
		var delay: float = 0.0
		if slot > 0:
			delay = maxf(0.0, v.offsets[s] + _rng.randf_range(-tuning.play_offset_jitter, tuning.play_offset_jitter))
		if delay <= 0.0:
			pl.play()
		else:
			_delayed.append([delay, pl])
		longest = maxf(longest, delay + v.stems[s].get_length() / pl.pitch_scale)
	if not click_like:
		_speaking_left = longest
	_hold_voice(longest)
	vocalized.emit(kind, v.stems[0])


## Imitateur : rejoue la voix d'un autre, un peu déformée.
func play_foreign(stream: AudioStream, pitch: float) -> void:
	if muted or stream == null:
		return
	var pl: AudioStreamPlayer3D = _layers[0]
	pl.stream = stream
	pl.pitch_scale = pitch
	pl.max_distance = tuning.voice_distance
	pl.volume_db = tuning.voice_volume_db
	pl.play()
	_speaking_left = stream.get_length() / pitch
	_hold_voice(_speaking_left)


func play_step(world_pos: Vector3, weight: float, dragged: bool) -> void:
	if muted or bank.is_empty():
		return
	var kind: StringName = &"slither" if dragged and bank.has(&"slither") else &"step"
	if not bank.has(kind):
		return
	var player: AudioStreamPlayer3D = _steps[_step_i % _steps.size()]
	_step_i += 1
	player.global_position = world_pos
	player.stream = _next(kind).stems[0]
	player.volume_db = lerpf(-20.0, -2.0, clampf(weight, 0.0, 1.0))
	player.pitch_scale = _rng.randf_range(0.9, 1.1)
	player.play()


## Compte une vocalise dans la limite globale pendant `seconds`.
func _hold_voice(seconds: float) -> void:
	if not _counted:
		active_voices += 1
		_counted = true
	_voice_left = maxf(_voice_left, seconds)


## Idempotent : ne décrémente qu'une fois par vocalise comptée, jamais sous zéro.
func _release_voice() -> void:
	if _counted:
		active_voices = maxi(active_voices - 1, 0)
		_counted = false
	_voice_left = 0.0


func _process(delta: float) -> void:
	if bank.is_empty() and _task < 0:
		if bank_source != null and is_instance_valid(bank_source):
			if bank_source.is_ready():
				_apply_bank(bank_source.bank)
		else:
			_task = WorkerThreadPool.add_task(_build_bank.bind(p, profile), false, "Voix de monstre procédural")
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_apply_bank(_pending)
		_pending = {}
	_speaking_left = maxf(_speaking_left - delta, 0.0)
	for i: int in range(_delayed.size() - 1, -1, -1):
		var e: Array = _delayed[i]
		e[0] = float(e[0]) - delta
		if float(e[0]) <= 0.0:
			_delayed.remove_at(i)
			(e[1] as AudioStreamPlayer3D).play()
	if _counted:
		_voice_left -= delta
		if _voice_left <= 0.0:
			_release_voice()
	if bank.is_empty() or muted:
		return
	var cat: StringName = director.tick(delta, _excitement, _counts)
	if cat == &"" or not bank.has(cat):
		return
	if active_voices >= tuning.max_voices and not _counted:
		return  # trop de monstres parlent déjà : celle-ci est sautée
	play(cat)


## Sortie de l'arbre (monstre libéré ou retiré) : la voix en cours ne compte plus dans la limite.
func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_release_voice()


## Libéré hors de l'arbre (jamais ajouté, ou déjà retiré) : même libération (idempotente).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_voice()
