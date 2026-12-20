class_name UndergroundSoundscape
extends Node
## Anime les émetteurs d'ambiance du souterrain (AudioStreamPlayer3D posés par
## UndergroundSoundPlacer) pour la caméra locale, seulement quand elle est sous terre : boucles à
## portée, sons ponctuels à intervalles irréguliers, et de temps en temps un bruit inexpliqué
## (RARE) joué loin de l'auditeur. Purement local (rien sur le réseau) ; l'aléatoire de lecture
## n'influence pas le monde.

## Groupe et métadonnées des émetteurs (tests).
const GROUP := &"underground_sound"
const TICK := 0.25
## Sons ponctuels joués en même temps, au plus.
const MAX_ACTIVE := 6
## Intervalle entre deux bruits inexpliqués (s) et distance à l'auditeur (m).
const RARE_EVERY := Vector2(70.0, 200.0)
const RARE_MIN_DIST := 12.0
const BUS := &"SFXIndoor"

## Vrai si un point (monde) est dans une galerie (UndergroundRuntime.is_inside).
var inside: Callable
var players: Array[AudioStreamPlayer3D] = []
var _types: Array[UndergroundSoundType] = []
var _next := PackedFloat32Array()
var _rare_left: float = 0.0
var _tick_left: float = 0.0
var _was_inside: bool = false
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "UndergroundSoundscape"
	_rng.seed = hash("underground_soundscape")
	_rare_left = _rng.randf_range(RARE_EVERY.x * 0.5, RARE_EVERY.y)


## Ajoute un émetteur (déjà dans l'arbre, sous le réseau).
func add(p: AudioStreamPlayer3D, t: UndergroundSoundType) -> void:
	players.append(p)
	_types.append(t)
	_next.append(_rng.randf_range(0.5, maxf(t.interval.y, 1.0)))


## Prépare un AudioStreamPlayer3D pour l'archétype t (sans flux : choisi à chaque lecture).
static func make_player(t: UndergroundSoundType) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = "Sound_%s" % t.id
	p.bus = BUS
	p.volume_db = t.volume_db
	p.unit_size = t.unit_size
	p.max_distance = t.max_distance
	p.attenuation_filter_cutoff_hz = t.filter_hz
	p.attenuation_filter_db = -18.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.panning_strength = 1.0
	p.add_to_group(GROUP)
	p.set_meta(&"sound_type", t.id)
	return p


func _process(dt: float) -> void:
	_tick_left -= dt
	if _tick_left > 0.0:
		return
	var step: float = TICK - _tick_left
	_tick_left = TICK
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var at: Vector3 = cam.global_position
	var under: bool = inside.is_valid() and bool(inside.call(at))
	if not under:
		if _was_inside:
			for p: AudioStreamPlayer3D in players:
				if is_instance_valid(p) and p.playing:
					p.stop()
		_was_inside = false
		return
	_was_inside = true
	tick(at, step)


## Une mise à jour pour un auditeur en at (monde), sous terre, step secondes après la précédente.
func tick(at: Vector3, step: float) -> void:
	var active: int = 0
	for p: AudioStreamPlayer3D in players:
		if is_instance_valid(p) and p.playing:
			active += 1
	for k: int in players.size():
		var p: AudioStreamPlayer3D = players[k]
		if not is_instance_valid(p):
			continue
		var t: UndergroundSoundType = _types[k]
		var d: float = p.global_position.distance_to(at)
		match t.mode:
			UndergroundSoundType.Mode.LOOP:
				if d < t.max_distance and not p.playing:
					_play(p, t, true)
				elif d > t.max_distance + 4.0 and p.playing:
					p.stop()
			UndergroundSoundType.Mode.ONESHOT:
				_next[k] -= step
				if _next[k] <= 0.0:
					_next[k] = _rng.randf_range(t.interval.x, t.interval.y)
					if d < t.max_distance and not p.playing and active < MAX_ACTIVE:
						_play(p, t, false)
						active += 1
	_rare_left -= step
	if _rare_left <= 0.0:
		_rare_left = _rng.randf_range(RARE_EVERY.x, RARE_EVERY.y)
		_play_rare(at)


func _play_rare(at: Vector3) -> void:
	var pool: Array[int] = []
	for k: int in players.size():
		if not is_instance_valid(players[k]) or _types[k].mode != UndergroundSoundType.Mode.RARE:
			continue
		var d: float = players[k].global_position.distance_to(at)
		if d >= RARE_MIN_DIST and d < _types[k].max_distance:
			pool.append(k)
	if pool.is_empty():
		return
	var k: int = pool[_rng.randi_range(0, pool.size() - 1)]
	_play(players[k], _types[k], false)


func _play(p: AudioStreamPlayer3D, t: UndergroundSoundType, loop: bool) -> void:
	if t.streams.is_empty():
		return
	var s: AudioStream = UndergroundSoundSynth.stream(t.streams[_rng.randi_range(0, t.streams.size() - 1)])
	if s == null:
		return
	p.stream = s
	p.pitch_scale = _rng.randf_range(t.pitch.x, t.pitch.y)
	p.play(_rng.randf() * s.get_length() if loop else 0.0)
