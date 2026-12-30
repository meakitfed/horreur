class_name ThreatSense
extends RefCounted
## Il sent les monstres de toutes les familles (MonsterTargets.all), plus loin que les joueurs et sans ligne de
## vue. Tient la menace la plus pressante, et donne de la voix par degrés (grognement, aboiement) quel que soit
## le comportement en cours : c'est ainsi qu'il prévient.

const CALM_AFTER := 6.0

var _mind: CompanionMind
var _threats: Dictionary[int, Threat] = {}
var _worst: Threat
## Secondes sans menace ; degré déjà signalé par le corps (comportement d'alerte).
var _quiet: float = INF
var acknowledged: int = 0:
	set(value):
		acknowledged = value
		_since_shown = 0.0
var _since_shown: float = 0.0
var _voice_in: float = 0.0


func _init(mind: CompanionMind) -> void:
	_mind = mind


## La plus pressante (null : aucune).
func worst() -> Threat:
	return _worst if _worst != null and _worst.alive() else null


func level() -> int:
	var w: Threat = worst()
	return w.level if w != null else 0


## Pression ressentie, 0..1.
func pressure() -> float:
	var w: Threat = worst()
	if w == null or w.level == 0:
		return 0.0
	var near: float = 1.0 - clampf(w.distance / _mind.tuning.scent_range, 0.0, 1.0)
	return clampf(([0.0, 0.1, 0.35, 0.65] as Array[float])[w.level] + near * 0.35, 0.0, 1.0)


func all() -> Array[Threat]:
	var out: Array[Threat] = []
	for t: Threat in _threats.values():
		if t.alive():
			out.append(t)
	return out


func tick(delta: float) -> void:
	var here: Dictionary[int, bool] = {}
	_worst = null
	for m: Node3D in MonsterTargets.all(_mind.companion.get_tree()):
		var id: int = m.get_instance_id()
		var distance: float = m.global_position.distance_to(_mind.position())
		if distance > _mind.tuning.scent_range * (_mind.tuning.scent_keep if _threats.has(id) else 1.0):
			continue
		here[id] = true
		if not _threats.has(id):
			_threats[id] = _meet(m)
		var t: Threat = _threats[id]
		t.approach = (t.last.distance_to(_mind.position()) - distance) / delta if t.last.is_finite() else 0.0
		t.last = m.global_position
		t.distance = distance
		_read(t)
		t.level = _level_of(t)
		if t.level > 0 and (_worst == null or t.level > _worst.level or (t.level == _worst.level and t.distance < _worst.distance)):
			_worst = t
	for id: int in _threats.keys():
		if not here.has(id):
			_forget(id)
	_quiet = _quiet + delta if _worst == null else 0.0
	_since_shown += delta
	if _quiet > CALM_AFTER:
		acknowledged = 0
	elif level() == 3 and acknowledged == 3 and _since_shown > _mind.tuning.alert_again:
		acknowledged = 2  # Toujours là, tout près : il lui fait face de nouveau.
	_warn(delta)


func _meet(m: Node3D) -> Threat:
	var t := Threat.new()
	t.node = m
	if m is Monster:
		t.on_grab = _on_grab.bind(t)
		(m as Monster).attack.started.connect(t.on_grab)
	return t


## Parti ou trop loin : il n'y pense plus.
func _forget(id: int) -> void:
	var t: Threat = _threats[id]
	if is_instance_valid(t.node) and t.on_grab.is_valid() and (t.node as Monster).attack.started.is_connected(t.on_grab):
		(t.node as Monster).attack.started.disconnect(t.on_grab)
	t.on_grab = Callable()  # Il tient la menace qui le tient.
	_threats.erase(id)


## Une saisie commence : il le sait tout de suite, sans attendre son prochain passage.
func _on_grab(victim: Node3D, t: Threat) -> void:
	t.grabbing = true
	t.chasing = true
	t.target = victim
	t.level = 3
	_worst = t


func _read(t: Threat) -> void:
	var was_chasing: bool = t.chasing
	var was_beaten: bool = t.beaten
	if t.node is Monster:
		var m: Monster = t.node as Monster
		t.grabbing = m.attack.active
		t.chasing = t.grabbing or m.state == Monster.CHASE
		t.beaten = m.state == Monster.HIT or m.state == Monster.RECOVER
		t.target = m.player if is_instance_valid(m.player) and (t.chasing or m.state == Monster.STALK) else null
		if m.state == Monster.HIT and not was_beaten and m.last_hit != null and m.last_hit.attacker != null \
				and t.distance < _mind.tuning.danger_range * 1.5:
			_mind.protected_by(m.last_hit.attacker)
	elif t.node is ProcMonster and (t.node as ProcMonster).brain != null:
		var state: int = (t.node as ProcMonster).brain.state
		t.chasing = state == PMBrain.State.ATTACK
		t.beaten = [PMBrain.State.STUNNED, PMBrain.State.FLEE, PMBrain.State.COWER].has(state)
		t.target = _nearest_player(t.node) if t.chasing or state == PMBrain.State.APPROACH else null
	if was_chasing and not t.chasing:
		t.drawn = false
		t.accepted = false


func _level_of(t: Threat) -> int:
	var u: CompanionTuning = _mind.tuning
	if t.beaten:
		return 1 if t.distance < u.growl_range else 0
	if t.chasing:
		return 3 if t.grabbing or t.distance < u.growl_range else 2
	if t.distance < u.danger_range:
		return 3
	if t.distance < u.growl_range or (t.distance < u.alert_range and t.approach > u.threat_approach):
		return 2
	return 1 if t.distance < u.alert_range else 0


func _nearest_player(m: Node3D) -> Node3D:
	var best: Node3D = null
	for p: Node3D in _mind.players():
		if best == null or m.global_position.distance_to(p.global_position) < m.global_position.distance_to(best.global_position):
			best = p
	return best


## Voix d'alerte : rien au premier degré, grognement au deuxième, aboiement au troisième. Près de son maître il
## préfère grogner ; « chut » le fait taire.
func _warn(delta: float) -> void:
	_voice_in -= delta
	var w: Threat = worst()
	if w == null or w.level < 2 or w.beaten or _voice_in > 0.0:
		return
	var body: CompanionBody = _mind.companion.body
	if _mind.silent > 0.0 or _mind.downed > 0.0 or _mind.dead or not body.is_inside_tree():
		return
	var rng: RandomNumberGenerator = _mind.rng
	var u: CompanionTuning = _mind.tuning
	var bark: float = lerpf(0.6, 1.0, _mind.personality.get_trait(&"vocal")) if w.level == 3 else 0.0
	if _mind.master_node() != null and _mind.near_leader(12.0):
		bark *= u.master_bark
	if rng.randf() < bark:
		body.speak(&"bark")
		_voice_in = rng.randf_range(u.bark_interval.x, u.bark_interval.y)
	else:
		body.speak(&"snarl" if w.level == 3 and _mind.boldness() > 0.6 and rng.randf() < 0.3 else &"growl")
		_voice_in = rng.randf_range(u.growl_interval.x, u.growl_interval.y)
