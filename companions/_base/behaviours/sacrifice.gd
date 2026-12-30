extends Behaviour
## Un joueur aimé est saisi, ou va l'être : il se jette sur le monstre, le lui fait lâcher, l'étourdit, le met en
## fuite, et en sort gravement blessé. Un seul tirage par poursuite ; certain pour un maître intime.

var _threat: Threat
var _leapt: bool = false


func score() -> float:
	if mind.downed > 0.0 or mind.dead:
		return 0.0
	if active:
		return 1.0
	for t: Threat in mind.threats.all():
		if _calls(t):
			if not t.drawn:
				t.drawn = true
				t.accepted = mind.rng.randf() < chance(t.target)
			if t.accepted:
				_threat = t
				return 1.0
	return 0.0


## Chance de se sacrifier pour ce joueur : 0 sans palier protecteur, puis selon l'affection et le courage.
func chance(who: Node3D) -> float:
	var peer: int = mind.peer_of(who)
	var level: BondLevel = mind.bonds.level(peer)
	if not level.protects:
		return 0.0
	if mind.masters.master == peer and level == mind.def.levels[mind.def.levels.size() - 1]:
		return 1.0
	var from: float = 0.0
	for l: BondLevel in mind.def.levels:
		if l.protects:
			from = l.min_affection
			break
	var span_of: Vector2 = mind.tuning.sacrifice_chance
	var love: float = clampf(inverse_lerp(from, 100.0, mind.bonds.state(peer).affection), 0.0, 1.0)
	return clampf(lerpf(span_of.x, span_of.y, love) * lerpf(0.85, 1.15, mind.personality.get_trait(&"courage")), 0.0, 1.0)


func enter() -> void:
	_leapt = false
	mind.set_limp(0.0)  # Il oublie sa patte.
	mind.drop_toy()


func tick(delta: float) -> bool:
	if not _threat.alive():
		return false
	if not (_threat.grabbing or (_threat.chasing and _threat.gap() < mind.tuning.sacrifice_imminent * 1.6)):
		return false
	var at: Vector3 = _threat.node.global_position
	gaze = MonsterTargets.center_of(_threat.node)
	var contact: float = mind.tuning.sacrifice_contact + MonsterTargets.radius_of(_threat.node) * 0.5
	if not _leapt and touches(at, contact + 1.8):
		_leapt = true
		body.play(&"attack")
		body.speak(&"snarl")
	if not touches(at, contact):  # Un étage plus bas n'est pas au contact : il prend l'escalier.
		body.go_to(at, &"run", contact * 0.9)
		return true
	strike(_threat)
	return false


## Au contact : il fait lâcher prise d'abord (un monstre qui saisit refuse les coups), puis frappe.
func strike(t: Threat) -> void:
	var u: CompanionTuning = mind.tuning
	var victim: Node3D = t.target if is_instance_valid(t.target) else null
	if t.node is Monster and (t.node as Monster).attack.active:
		(t.node as Monster).attack.release()
	var at: Vector3 = t.node.global_position
	t.node.call(&"apply_hit", MonsterHit.create(mind.position(), at - mind.position(), u.sacrifice_stun, u.sacrifice_flee, u.sacrifice_knockback))
	t.grabbing = false
	t.chasing = false
	t.beaten = true
	mind.saved_peer = mind.peer_of(victim) if is_instance_valid(victim) else 0
	body.speak(&"yelp")
	mind.companion.go_down()
	mind.companion.sacrificed.emit(mind.saved_peer, t.node)


func _calls(t: Threat) -> bool:
	if not t.chasing or t.beaten or not is_instance_valid(t.target) or not mind.players().has(t.target):
		return false
	return t.distance < mind.tuning.sacrifice_range and (t.grabbing or t.gap() < mind.tuning.sacrifice_imminent)
