class_name BondBook
extends RefCounted
## Relations du compagnon avec tous les joueurs (hôte seulement).
## Seules portes d'entrée : apply (événement de soin) et tick (présence, oubli).

signal level_changed(peer: int, old: BondLevel, new: BondLevel)

const SECONDS_PER_MINUTE: float = 60.0

var _def: CompanionDef
var _tuning: BondTuning
var _states: Dictionary[int, BondState] = {}


func _init(def: CompanionDef) -> void:
	_def = def
	_tuning = def.bond


## Relation avec ce joueur, créée au besoin.
func state(peer: int) -> BondState:
	if not _states.has(peer):
		var fresh := BondState.new()
		fresh.affection = _tuning.start_affection
		fresh.trust = _tuning.start_trust
		fresh.level = _reached_level(fresh)
		_states[peer] = fresh
	return _states[peer]


## Joueurs avec qui une relation existe.
func peers() -> Array[int]:
	return _states.keys()


## Applique un soin, scale l'atténue ou l'amplifie. Rend l'événement (ses besoins et son message
## sont à la charge de l'appelant), null s'il est inconnu.
func apply(peer: int, care: StringName, scale: float = 1.0) -> CareEvent:
	var event: CareEvent = _def.care(care)
	if event == null:
		return null
	var s: BondState = state(peer)
	var repeat: float = s.repeats.get(care, 0.0)
	var gain: float = scale * pow(1.0 - event.fatigue, repeat)
	if event.fatigue > 0.0:
		s.repeats[care] = repeat + 1.0
	s.absent = 0.0
	s.familiarity = clampf(s.familiarity + _effect(event.familiarity, gain, scale), 0.0, 100.0)
	_add_affection(s, _effect(event.affection, gain, scale))
	s.trust = clampf(s.trust + _effect(event.trust, gain, scale), 0.0, 100.0)
	s.care = clampf(s.care + _effect(event.care, gain, scale), 0.0, 100.0)
	_update_floors(s, event.affection < 0.0, event.trust < 0.0)
	_update_level(peer, s)
	return event


## near : pair -> distance (m) des joueurs vivants proches. Ne pas y mettre un joueur dont la présence
## ne doit pas rassurer (il court sur lui, il se bat…).
func tick(delta: float, near: Dictionary) -> void:
	for peer: int in near:
		state(peer)
	for peer: int in _states.keys():
		var s: BondState = _states[peer]
		var distance: float = near.get(peer, INF)
		s.care *= _decay(delta, _tuning.care_half_life)
		_recover_repeats(s, delta)
		if distance < _tuning.far_distance:
			_stay(peer, s, delta, distance)
		else:
			_forget_slowly(s, delta)
		_update_level(peer, s)


func level(peer: int) -> BondLevel:
	return _def.levels[state(peer).level]


func level_index(peer: int) -> int:
	return state(peer).level


## Score d'attachement, qui départage les maîtres possibles.
func score(peer: int) -> float:
	var s: BondState = state(peer)
	return (s.affection * _tuning.affection_weight + s.trust * _tuning.trust_weight
			+ s.familiarity * _tuning.familiarity_weight + s.care * _tuning.care_weight)


## Efface la relation (joueur parti de la partie).
func forget(peer: int) -> void:
	_states.erase(peer)


## Copie lisible, pour le débogage et le réseau : pair -> valeurs.
func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for peer: int in _states:
		out[peer] = _states[peer].to_dict()
	return out


## Seuls les gains s'émoussent.
func _effect(value: float, gain: float, scale: float) -> float:
	return value * (gain if value > 0.0 else scale)


## Un gain s'arrête au plafond de familiarité, sans rien retirer à qui le dépasse déjà.
func _add_affection(s: BondState, amount: float) -> void:
	var top: float = 100.0
	if amount > 0.0:
		top = maxf(s.affection, _tuning.affection_cap(s.familiarity))
	s.affection = clampf(s.affection + amount, -100.0, top)


func _update_floors(s: BondState, lost_affection: bool, lost_trust: bool) -> void:
	var earned: float = maxf(s.affection, 0.0) * _tuning.floor_ratio
	s.floor = minf(s.floor, earned) if lost_affection else maxf(s.floor, earned)
	var earned_trust: float = s.trust * _tuning.floor_ratio
	s.trust_floor = minf(s.trust_floor, earned_trust) if lost_trust else maxf(s.trust_floor, earned_trust)


func _stay(peer: int, s: BondState, delta: float, distance: float) -> void:
	s.absent = 0.0
	var gain: float = _tuning.familiarity_per_minute * _tuning.nearness(distance) * delta / SECONDS_PER_MINUTE
	s.familiarity = minf(s.familiarity + gain, 100.0)
	if distance > _tuning.near_distance or _tuning.presence_care.is_empty():
		return
	s.presence += delta
	if s.presence >= _tuning.presence_interval:
		s.presence -= _tuning.presence_interval
		apply(peer, _tuning.presence_care)


func _forget_slowly(s: BondState, delta: float) -> void:
	s.absent += delta
	if s.absent < _tuning.forget_delay:
		return
	s.familiarity *= _decay(delta, _tuning.familiarity_half_life)
	s.trust = _toward(s.trust, s.trust_floor, _decay(delta, _tuning.trust_half_life))
	var half_life: float = _tuning.grudge_half_life if s.affection < 0.0 else _tuning.affection_half_life
	s.affection = _toward(s.affection, s.floor, _decay(delta, half_life))


func _toward(value: float, target: float, keep: float) -> float:
	return target + (value - target) * keep


## Part conservée après delta secondes, demi-vie en minutes.
func _decay(delta: float, half_life: float) -> float:
	return pow(0.5, delta / (half_life * SECONDS_PER_MINUTE))


func _recover_repeats(s: BondState, delta: float) -> void:
	for care: StringName in s.repeats.keys():
		var left: float = s.repeats[care] - delta / maxf(_def.care(care).recovery, 0.001)
		if left > 0.0:
			s.repeats[care] = left
		else:
			s.repeats.erase(care)


## Plus haut palier dont tous les seuils sont atteints.
func _reached_level(s: BondState) -> int:
	for i: int in range(_def.levels.size() - 1, 0, -1):
		if _def.levels[i].reached_by(s):
			return i
	return 0


func _update_level(peer: int, s: BondState) -> void:
	var old: int = s.level
	var new: int = _reached_level(s)
	if new < old:
		new = old
		while new > 0 and not _def.levels[new].reached_by(s, _tuning.level_hysteresis):
			new -= 1
	if new != old:
		s.level = new
		level_changed.emit(peer, _def.levels[old], _def.levels[new])
