class_name PMBrain
extends Node
## Comportement d'un monstre procédural : réagit à la lampe, au bruit, au joueur et aux autres
## monstres selon sa personnalité (gènes « esprit ») et ses combos. Pilote ProcMonster
## (vitesse voulue, regard, gestes). Relations sociales : PMBrainSocial.

enum State { IDLE, WANDER, APPROACH, STARE, FLEE, ATTACK, FROZEN, MOTH, SOCIAL, INVESTIGATE, COWER, STUNNED }
const STATE_NAMES: PackedStringArray = ["immobile", "se balade", "s'approche", "observe", "fuit",
		"attaque", "figé", "tourne autour de la lampe", "social", "enquête sur un bruit", "se cache",
		"étourdi"]
const L := PMGeneTable.Light

var m: ProcMonster
var p: PMPhenotype
var w: PMWorld
var rng := RandomNumberGenerator.new()

var state: int = State.WANDER
var state_time: float = 0.0
var target: Vector3 = Vector3.ZERO
var flee_from: Vector3 = Vector3.ZERO
var partner: ProcMonster = null
var relation: int = PMSocial.Rel.IGNORE
var awareness: float = 0.0
var attack_cooldown: float = 0.0
var attacks: int = 0
var orbit: float = 0.0
var _think: float = 0.0
var _noise_seen: float = -100.0
var _social_cooldown: float = 3.0
var _panic_done: bool = false
## Coup reçu (on_hit) : temps étourdi restant, puis durée minimale de la fuite qui suit.
var _stun: float = 0.0
var _flee_hold: float = 0.0
## Gestes / voix d'un partenaire à reproduire (imitateur) : [délai, action ou flux].
var _echo: Array = []
var _last_echo: float = -1.0


func setup(monster: ProcMonster) -> void:
	m = monster
	p = m.phen
	w = m.world
	rng.seed = hash("pm_brain:%d:%d" % [p.genome.seed_id, w.monsters.size()])
	orbit = rng.randf() * TAU
	if p.has_fx(&"ceiling") and w.ceiling_height > 0.0:
		m.set_on_ceiling(true, w.ceiling_height)
	_enter(State.WANDER)


func state_name() -> String:
	var s: String = STATE_NAMES[state]
	if state == State.SOCIAL and partner != null:
		s += " : " + PMSocial.NAMES[relation]
	return s


func _enter(s: int) -> void:
	if state == State.FROZEN:
		m.frozen = false
	if state == State.COWER or state == State.FLEE or state == State.STUNNED:
		m.animator.hide_face = 0.0
	if s != State.FLEE and s != State.STUNNED:
		_flee_hold = 0.0
	if state == State.SOCIAL and m.carried_by != null and s != State.SOCIAL:
		m.carried_by = null
	state = s
	state_time = 0.0
	_last_echo = -1.0
	m.has_face_point = false
	m.animator.curious = 0.0
	match s:
		State.WANDER:
			target = _random_point()
		State.FROZEN:
			m.frozen = true
		State.ATTACK:
			attacks = 0


func _process(delta: float) -> void:
	if m == null:
		return
	state_time += delta
	attack_cooldown -= delta
	_social_cooldown -= delta
	_update_echo(delta)
	if state == State.STUNNED:
		_stunned(delta)
		return
	var exposure: float = w.light_exposure(m.head_world())
	m.light_exposure = exposure
	var player: Vector3 = w.ground_for(m.global_position)
	var dist: float = _flat(m.global_position).distance_to(player)
	var noticing: float = 1.0 if dist < 4.0 + p.curiosity * 4.0 + w.notice_bonus or exposure > 0.15 else 0.0
	awareness = move_toward(awareness, noticing, delta * (0.6 if noticing > 0.0 else 0.15))
	_react_to_light(exposure)
	_think -= delta
	if _think <= 0.0:
		_think = 0.25
		_decide(dist)
	_act(delta, dist, exposure)


func _react_to_light(exposure: float) -> void:
	var light_states: Array[int] = [State.FROZEN, State.FLEE, State.COWER, State.MOTH]
	if exposure > 0.3:
		match p.light_response:
			L.FREEZE:
				if state != State.FROZEN:
					_enter(State.FROZEN)
			L.FLEE:
				if state != State.FLEE:
					flee_from = w.light_origin_for(m.global_position)
					_enter(State.FLEE)
					if p.has_fx(&"light_panic") and not _panic_done:
						m.play_action(&"scream")
						_panic_done = true
			L.HIDE:
				if state != State.COWER:
					_enter(State.COWER)
			L.MOTH:
				if state != State.MOTH:
					_enter(State.MOTH)
			L.ENRAGED:
				if state != State.ATTACK:
					_enter(State.ATTACK)
	elif exposure < 0.1 and light_states.has(state) and state_time > 0.8:
		_panic_done = false
		if state == State.FROZEN and p.has_fx(&"statue"):
			_enter(State.ATTACK)  # dans le noir, la statue bondit
		elif state != State.FLEE or state_time > maxf(2.5, _flee_hold):
			_enter(State.WANDER)


func _decide(dist: float) -> void:
	if [State.FROZEN, State.COWER, State.MOTH].has(state):
		return
	if state == State.FLEE and state_time < maxf(2.5, _flee_hold):
		return
	# Bruit frais.
	if w.noise_age() < 0.5 and w.noise_time != _noise_seen and w.hears_noise(m.global_position):
		_noise_seen = w.noise_time
		if p.noise_attraction > 0.5:
			target = w.noise_position
			_enter(State.INVESTIGATE)
			return
		if p.timidity > 0.6:
			flee_from = w.noise_position
			_enter(State.FLEE)
			return
		m.play_action(&"flinch")
	if state == State.SOCIAL:
		if PMBrainSocial.should_stop(self):
			_social_cooldown = rng.randf_range(4.0, 9.0)
			_enter(State.WANDER)
		return
	if [State.ATTACK, State.INVESTIGATE].has(state) and state_time < 12.0:
		return
	if _social_cooldown <= 0.0 and PMBrainSocial.try_start(self):
		return
	if awareness > 0.5:
		if p.aggression > 0.65 and state != State.ATTACK and attack_cooldown < -4.0:
			_enter(State.ATTACK)
			return
		if p.timidity > 0.65 and dist < 3.5:
			flee_from = w.ground_for(m.global_position)
			_enter(State.FLEE)
			return
		if p.curiosity > 0.5 and state != State.APPROACH and state != State.STARE:
			_enter(State.APPROACH)
			return
	match state:
		State.WANDER:
			if state_time > rng.randf_range(6.0, 14.0):
				_enter(State.IDLE)
		State.IDLE:
			if state_time > rng.randf_range(3.0, 8.0):
				_enter(State.WANDER)
		State.STARE:
			var limit: float = 9.0 if p.has_fx(&"stare") else 5.0
			if state_time > limit:
				_enter(State.ATTACK if p.aggression > 0.55 else State.WANDER)
		State.APPROACH:
			if state_time > 10.0:
				_enter(State.WANDER)
		State.FLEE:
			_enter(State.COWER if p.timidity > 0.75 else State.IDLE)


func _act(delta: float, dist: float, exposure: float) -> void:
	var eye: Vector3 = w.eye_for(m.global_position)
	var excite: float = 0.0
	m.look_at_point(eye, awareness * 0.8)
	match state:
		State.IDLE:
			m.desired_velocity = Vector3.ZERO
		State.WANDER:
			if _flat(m.global_position).distance_to(_flat(target)) < 0.5:
				target = _random_point()
			m.desired_velocity = seek(target, p.speed * 0.6)
			m.look_at_point(target + Vector3.UP * 1.0, maxf(awareness * 0.8, 0.25))
		State.APPROACH:
			var stop: float = 1.6 + m.radius()
			m.desired_velocity = seek(w.ground_for(m.global_position), p.speed * 0.85, stop)
			if dist < stop + 0.2:
				_enter(State.STARE)
			excite = 0.3
		State.STARE:
			m.desired_velocity = Vector3.ZERO
			m.face_point = w.ground_for(m.global_position)
			m.has_face_point = true
			m.look_at_point(eye, 1.0)
			m.animator.curious = 1.0
			excite = 0.4
		State.FLEE:
			var away: Vector3 = _flat(m.global_position) - _flat(flee_from)
			away = away.normalized() if away.length() > 0.01 else Vector3.BACK
			m.desired_velocity = seek(m.global_position + away * 4.0, p.speed * 1.6)
			m.look_at_point(flee_from + Vector3.UP, 0.5)
			m.animator.hide_face = 1.0 if p.has_fx(&"light_panic") else 0.0
			excite = 1.0
		State.ATTACK:
			_attack(dist)
			excite = 1.0
		State.FROZEN:
			m.desired_velocity = Vector3.ZERO
		State.MOTH:
			var center: Vector3 = _flat(w.light_origin_for(m.global_position))
			orbit += delta * p.speed / 1.6
			m.desired_velocity = seek(center + Vector3(cos(orbit), 0.0, sin(orbit)) * 1.6, p.speed * 1.2)
			m.look_at_point(w.light_origin_for(m.global_position), 1.0)
			excite = 0.6 + exposure * 0.4
		State.INVESTIGATE:
			m.desired_velocity = seek(target, p.speed * (1.3 if p.has_fx(&"sniffer") else 0.9), 0.6)
			m.look_at_point(target, 0.6)
			if _flat(m.global_position).distance_to(_flat(target)) < 0.8:
				m.play_action(&"sniff")
				_enter(State.IDLE)
			excite = 0.5
		State.COWER:
			m.desired_velocity = Vector3.ZERO
			m.animator.hide_face = 1.0
			if not m.animator.actions.is_busy():
				m.play_action(&"cower")
			excite = 0.7
		State.SOCIAL:
			excite = PMBrainSocial.act(self, delta)
	m.excitement = move_toward(m.excitement, excite, delta * 1.5)


## Coup reçu (ProcMonster.apply_hit) : étourdi (visage caché, sourd et aveugle) hit.stun s, puis
## fuit loin d'où venait le coup pendant au moins hit.flee s.
func on_hit(hit: MonsterHit) -> void:
	_stun = maxf(hit.stun, 0.05)
	_flee_hold = hit.flee
	flee_from = hit.origin
	_enter(State.STUNNED)
	m.play_action(&"flinch")


func _stunned(delta: float) -> void:
	m.desired_velocity = Vector3.ZERO
	m.animator.hide_face = 1.0
	m.excitement = move_toward(m.excitement, 0.8, delta * 1.5)
	_stun -= delta
	if _stun <= 0.0:
		_enter(State.FLEE if _flee_hold > 0.0 else State.WANDER)


func _attack(dist: float) -> void:
	var reach: float = 1.0 + m.radius() + p.arm_len * 0.4
	m.look_at_point(w.eye_for(m.global_position), 1.0)
	if dist > reach:
		m.desired_velocity = seek(w.ground_for(m.global_position), p.speed * (1.4 if not p.has_fx(&"statue") else 2.2), reach * 0.8)
	else:
		m.desired_velocity = Vector3.ZERO
		m.face_point = w.ground_for(m.global_position)
		m.has_face_point = true
		if attack_cooldown <= 0.0:
			m.play_action(&"attack")
			attack_cooldown = 2.2 if not p.has_fx(&"frenzy") else 1.1
			attacks += 1
	if attacks >= 3 or state_time > 14.0:
		attack_cooldown = 6.0
		_enter(State.WANDER)


## Vitesse voulue vers un point, avec arrivée douce et séparation des autres monstres.
func seek(point: Vector3, speed: float, arrive: float = 0.3) -> Vector3:
	var d: float = _flat(point).distance_to(_flat(m.global_position))
	# Direction : prochain point de passage (navigation du monde) ; arrivée : vraie cible.
	var to: Vector3 = _flat(w.steer_point(m, point)) - _flat(m.global_position)
	var v: Vector3 = Vector3.ZERO
	if d > arrive and to.length() > 0.001:
		v = to.normalized() * speed * clampf((d - arrive) / 0.8, 0.2, 1.0)
	for other: Node3D in w.monsters:
		if other == m or not is_instance_valid(other) or other == m.carried_by:
			continue
		var om: ProcMonster = other as ProcMonster
		if om == null or om.carried_by == m:
			continue
		var away: Vector3 = _flat(m.global_position) - _flat(om.global_position)
		var min_d: float = (m.radius() + om.radius()) * 0.9
		if away.length() < min_d and away.length() > 0.001:
			v += away.normalized() * (min_d - away.length()) * 3.0
	return v


func echo(delay: float, what: Variant) -> void:
	if state_time - _last_echo < 1.5 and _last_echo >= 0.0:
		return  # deux imitateurs face à face ne s'imitent pas à l'infini
	_last_echo = state_time
	_echo.append([delay, what])


## Imitateur : le partenaire fait un geste.
func echo_action(action: StringName) -> void:
	if state == State.SOCIAL and relation == PMSocial.Rel.MIMIC:
		echo(0.35, action)


## Imitateur : le partenaire vocalise.
func echo_voice(_kind: StringName, stream: AudioStream) -> void:
	if state == State.SOCIAL and relation == PMSocial.Rel.MIMIC:
		echo(0.5, stream)


func _update_echo(delta: float) -> void:
	for i: int in range(_echo.size() - 1, -1, -1):
		var e: Array = _echo[i]
		e[0] = float(e[0]) - delta
		if float(e[0]) <= 0.0:
			_echo.remove_at(i)
			if e[1] is StringName:
				m.play_action(e[1])
			elif e[1] is AudioStream:
				m.audio.play_foreign(e[1], 1.12)


func _random_point() -> Vector3:
	return w.pick_wander_point(rng, m.global_position)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
