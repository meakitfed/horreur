class_name GaitMotor
extends RefCounted
## Cerveau de la locomotion, sans nœud : d'après l'état demandé et la vitesse locale, donne à chaque
## image la liste des clips à mélanger (names, times, weights), lue par LocomotionNode.
## - États (LocoState) : chacun a un poids lissé par ressort ; un changement en plein fondu repart de
##   la pose en cours, sans saut.
## - Allures : une seule phase de pas pour tous les clips. Elle avance de la distance réellement
##   parcourue divisée par la foulée du mélange en cours : les pieds ne patinent pas.

## Durée d'un cycle cuit (s) : les clips d'allure font tous une seconde.
const CYCLE := 1.0
const MIN_WEIGHT := 0.002

var settings: LocomotionSettings
var names: Array[StringName] = []
var times: Array[float] = []
var weights: Array[float] = []

## Phase des pas (0..1) : le pied gauche se pose à 0, le droit à 0,5.
var phase: float = 0.0
## Pas posés depuis le début (bruits de pas).
var steps: int = 0
var stance: float = 0.5
## Vrai tant que les jambes suivent une allure (faux : arrêt, petits pas de replacement).
var moving: bool = false
## Part de la foulée complète (0 : repos, 1 : marche ou plus).
var amount: float = 0.0
## Vitesse locale lissée (x gauche, y avant, m/s) et son accélération.
var velocity := Vector2.ZERO
var accel := Vector2.ZERO
## Part du corps dans un état où les pieds touchent le sol.
var grounded: float = 1.0
## Choisit le pied qui part le premier : (direction) -> côté (0 gauche, 1 droite).
var first_foot: Callable

var current: StringName = &"move"
var _springs: Dictionary[StringName, Vector2] = {}
var _clocks: Dictionary[StringName, float] = {}
var _rings: Dictionary[StringName, Array] = {}
var _lengths: Dictionary[StringName, float] = {}
var _vx := Vector2.ZERO
var _vy := Vector2.ZERO
var _stance_sum: float = 0.0
var _heading := Vector2(0.0, 1.0)


## speeds : vitesse (m/s) de chaque allure.
func _init(p_settings: LocomotionSettings, lib: AnimationLibrary, speeds: Dictionary[StringName, float]) -> void:
	settings = p_settings
	for s: LocoState in settings.states:
		_springs[s.id] = Vector2(1.0 if s.id == current else 0.0, 0.0)
		_clocks[s.id] = s.start
		_lengths[s.id] = lib.get_animation(s.clip).length
		var rings: Array = []
		for g: StringName in s.gaits:
			rings.append(GaitRing.create(lib, g, speeds[g]))
		_rings[s.id] = rings


## État affiché (id d'un LocoState). strength : part de l'état, le reste allant à under.
func step(dt: float, state: StringName, raw: Vector2, strength: float = 1.0, under: StringName = &"move") -> void:
	if state != current:
		if weight_of(state) < 0.05:
			_clocks[state] = _state(state).start
		current = state
	_smooth_velocity(dt, raw)
	_advance_states(dt, state, strength, under)
	names.clear()
	times.clear()
	weights.clear()
	var travel: float = 0.0
	var share: float = 0.0
	var total: float = 0.0
	grounded = 0.0
	amount = 0.0
	_stance_sum = 0.0
	for s: LocoState in settings.states:
		total += maxf(_springs[s.id].x, 0.0)
	for s: LocoState in settings.states:
		var w: float = maxf(_springs[s.id].x, 0.0) / total
		grounded += w if s.grounded else 0.0
		if w < MIN_WEIGHT:
			continue
		if s.gaits.is_empty():
			_push(CharacterModel.anim(s.clip), _clocks[s.id], w)
			continue
		var stride: float = _push_gaits(s, w)
		travel += stride * w
		share += w
	if share > 0.0:
		stance = _stance_sum / share
	_advance_phase(dt, raw, travel / share if share > 0.0 else 0.0)


func weight_of(state: StringName) -> float:
	return maxf(_springs[state].x, 0.0) if _springs.has(state) else 0.0


func has_state(state: StringName) -> bool:
	return _springs.has(state)


## Le clip de l'état courant, s'il ne boucle pas, est fini.
func finished(state: StringName) -> bool:
	return _clocks[state] >= _lengths[state] - 0.05


## Pied s posé à la phase en cours, d'après l'allure.
func planted(s: int) -> bool:
	return foot_phase(s) < stance


## Avancée du vol du pied s (0 : décolle, 1 : se pose).
func swing(s: int) -> float:
	return clampf((foot_phase(s) - stance) / maxf(1.0 - stance, 0.01), 0.0, 1.0)


func foot_phase(s: int) -> float:
	return fposmod(phase - 0.5 * s, 1.0)


func _state(id: StringName) -> LocoState:
	for s: LocoState in settings.states:
		if s.id == id:
			return s
	return settings.states[0]


func _smooth_velocity(dt: float, raw: Vector2) -> void:
	_vx = Damp.spring(_vx, raw.x, settings.velocity_stiffness, dt)
	_vy = Damp.spring(_vy, raw.y, settings.velocity_stiffness, dt)
	velocity = Vector2(_vx.x, _vy.x)
	accel = Vector2(_vx.y, _vy.y)
	var speed: float = velocity.length()
	if speed > 0.05:
		_heading = velocity / speed


func _advance_states(dt: float, state: StringName, strength: float, under: StringName) -> void:
	var stiffness: float = 4.7 / maxf(_state(state).blend_time, 0.01)
	for s: LocoState in settings.states:
		var target: float = strength if s.id == state else 0.0
		if s.id == under and s.id != state:
			target += 1.0 - strength
		_springs[s.id] = Damp.spring(_springs[s.id], target, stiffness, dt)
		var t: float = _clocks[s.id] + dt * s.speed
		_clocks[s.id] = fposmod(t, _lengths[s.id]) if s.loop else minf(t, _lengths[s.id])


## Repos + allures d'un état ; renvoie les mètres par cycle du mélange.
func _push_gaits(s: LocoState, w: float) -> float:
	var rings: Array = _rings[s.id]
	var speed: float = velocity.length()
	var slow: GaitRing = rings[0]
	# Raccord doux vers le repos ; la foulée est entière dès full_stride_at.
	var full: float = clampf(speed / (slow.speed * settings.full_stride_at), 0.0, 1.0)
	full *= 2.0 - full
	amount += w * full
	_push(CharacterModel.anim(s.clip), _clocks[s.id], w * (1.0 - full))
	var hi: int = mini(1, rings.size() - 1)
	while hi < rings.size() - 1 and speed > (rings[hi] as GaitRing).speed:
		hi += 1
	var lo: int = maxi(hi - 1, 0)
	var fast: GaitRing = rings[hi]
	slow = rings[lo]
	var up: float = 0.0
	if hi != lo:
		up = clampf((speed - slow.speed) / maxf(fast.speed - slow.speed, 0.01), 0.0, 1.0)
	_stance_sum += w * lerpf(slow.stance, fast.stance, up)
	var stride: float = _push_ring(slow, w * full * (1.0 - up)) * (1.0 - up)
	if up > 0.0:
		stride += _push_ring(fast, w * full * up) * up
	return stride * full


func _push_ring(r: GaitRing, w: float) -> float:
	r.aim(_heading)
	_push(r.clips[r.a], phase * CYCLE, w * (1.0 - r.mix))
	_push(r.clips[r.b], phase * CYCLE, w * r.mix)
	return r.stride


func _push(clip: StringName, time: float, w: float) -> void:
	if w < MIN_WEIGHT * 0.5:
		return
	names.append(clip)
	times.append(time)
	weights.append(w)


func _advance_phase(dt: float, raw: Vector2, stride: float) -> void:
	var speed: float = maxf(raw.dot(_heading), 0.0)
	var was: bool = moving
	moving = grounded > 0.5 and speed > (settings.stop_speed if moving else settings.start_speed)
	if moving and not was and amount < 0.05:
		# Départ : le pied resté derrière décolle tout de suite, l'autre porte.
		var side: int = int(first_foot.call(_heading)) if first_foot.is_valid() else 0
		phase = fposmod(stance + 0.5 * side, 1.0)
	if not moving or stride < 0.02:
		return
	var before: float = phase * 2.0
	var after: float = before + 2.0 * minf(speed / stride, settings.max_cadence) * dt
	steps += int(after) - int(before)
	phase = fposmod(after * 0.5, 1.0)
