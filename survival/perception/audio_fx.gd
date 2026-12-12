class_name AudioFX
extends Node
## Rendu local de l'ouïe du joueur local : passe-bas + baisse de volume sur le bus Master
## (hearing_muffle) et sifflement synthétisé (hearing_ring). Les effets du bus sont ajoutés à
## l'entrée dans l'arbre, retirés à la sortie, et désactivés quand l'ouïe est normale (aucun coût).

const MIX_RATE: float = 44100.0
## Fréquence de coupure sans étouffement (Hz).
const OPEN_CUTOFF_HZ: float = 20000.0

var tuning: SurvivalTuning
## Stats du joueur local (posé par SurvivalGame).
var stats: SurvivorStats
var muffle: float = 0.0
var ring: float = 0.0
var lowpass: AudioEffectLowPassFilter
var amplify: AudioEffectAmplify
var ring_player: AudioStreamPlayer

var _bus: int = -1
var _playback: AudioStreamGeneratorPlayback
var _phase: float = 0.0
var _beat: float = 0.0


func _init(t: SurvivalTuning = null) -> void:
	name = &"AudioFX"
	tuning = t if t != null else SurvivalRegistry.tuning()
	lowpass = AudioEffectLowPassFilter.new()
	lowpass.cutoff_hz = OPEN_CUTOFF_HZ
	amplify = AudioEffectAmplify.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.1
	ring_player = AudioStreamPlayer.new()
	ring_player.name = &"Ring"
	ring_player.stream = gen
	add_child(ring_player)


func _enter_tree() -> void:
	_bus = AudioServer.get_bus_index(&"Master")
	if _bus < 0:
		return
	AudioServer.add_bus_effect(_bus, lowpass)
	AudioServer.add_bus_effect(_bus, amplify)
	_set_enabled(false)


func _exit_tree() -> void:
	AudioQuiesce.retire(ring_player)  # Générateur gardé le temps que le fil audio lâche la lecture.
	_playback = null
	if _bus < 0:
		return
	for i: int in range(AudioServer.get_bus_effect_count(_bus) - 1, -1, -1):
		var e: AudioEffect = AudioServer.get_bus_effect(_bus, i)
		if e == lowpass or e == amplify:
			AudioServer.remove_bus_effect(_bus, i)
	_bus = -1


func _process(dt: float) -> void:
	var p: PerceptionProfile = stats.profile if stats != null and is_instance_valid(stats) else null
	update_hearing(p, dt)
	_fill_ring()


## Rapproche l'ouïe du profil (dt <= 0 : immédiat) et règle bus et sifflement.
func update_hearing(target: PerceptionProfile, dt: float) -> void:
	var w: float = 1.0 if dt <= 0.0 else 1.0 - exp(-tuning.perception_smoothing * dt)
	var goal_m: float = target.get_value(Stat.HEARING_MUFFLE) if target != null else 0.0
	var goal_r: float = target.get_value(Stat.HEARING_RING) if target != null else 0.0
	muffle = goal_m if absf(muffle - goal_m) < 0.001 else lerpf(muffle, goal_m, w)
	ring = goal_r if absf(ring - goal_r) < 0.001 else lerpf(ring, goal_r, w)
	var on: bool = muffle > PerceptionProfile.EPSILON
	_set_enabled(on)
	if on:
		# Courbe perceptive : la coupure descend vite au début.
		lowpass.cutoff_hz = lerpf(OPEN_CUTOFF_HZ, tuning.muffle_min_cutoff_hz, sqrt(muffle))
		amplify.volume_db = tuning.muffle_volume_db * muffle
	if ring > PerceptionProfile.EPSILON:
		ring_player.volume_db = tuning.ring_volume_db + linear_to_db(ring)
		if not ring_player.playing and ring_player.is_inside_tree():
			ring_player.play()
			_playback = ring_player.get_stream_playback() as AudioStreamGeneratorPlayback
	elif ring_player.playing:
		ring_player.stop()
		_playback = null


func is_muffle_enabled() -> bool:
	return _bus >= 0 and _effect_index(lowpass) >= 0 and AudioServer.is_bus_effect_enabled(_bus, _effect_index(lowpass))


func _set_enabled(on: bool) -> void:
	if _bus < 0:
		return
	for e: AudioEffect in [lowpass, amplify]:
		var i: int = _effect_index(e)
		if i >= 0 and AudioServer.is_bus_effect_enabled(_bus, i) != on:
			AudioServer.set_bus_effect_enabled(_bus, i, on)


func _effect_index(effect: AudioEffect) -> int:
	if _bus < 0:
		return -1
	for i: int in AudioServer.get_bus_effect_count(_bus):
		if AudioServer.get_bus_effect(_bus, i) == effect:
			return i
	return -1


## Sinusoïde aiguë avec léger battement (sifflement d'oreille).
func _fill_ring() -> void:
	if _playback == null or not ring_player.playing:
		return
	var step: float = TAU * tuning.ring_frequency_hz / MIX_RATE
	for i: int in _playback.get_frames_available():
		var s: float = sin(_phase) * (0.85 + 0.15 * sin(_beat))
		_playback.push_frame(Vector2(s, s) * 0.5)
		_phase = fmod(_phase + step, TAU)
		_beat = fmod(_beat + TAU * 3.0 / MIX_RATE, TAU)
