extends OrderBehaviour
## Se jette sur un monstre, mord, s'écarte et recommence. Étage « ordre » : la cible visée (jamais un joueur : seuls
## les monstres sont cherchés) ; étage « danger » (divert) : diversion, quand le monstre chasse quelqu'un qu'il aime.
## params : bites (Vector2), stun (s), flee (s), knockback (m/s), wound (dégâts reçus), wound_chance, range (m), grit
## (hardiesse et affection exigées pour une diversion).

var _target: Node3D
var _bites: int = 0
var _back: float = 0.0
var _dodging: bool = false


func score() -> float:
	if def.tier == BehaviourDef.Tier.ORDER:
		return super()
	if mind.order_forbids_defence():
		return 0.0
	if active:
		return 1.0 if _valid() else 0.0
	var t: Threat = mind.threats.worst()
	if t == null or not t.chasing or t.beaten or mind.limp > 0.0 or not is_instance_valid(t.target):
		return 0.0
	if not mind.level_of(t.target).protects or t.distance > pf(&"range", 16.0):
		return 0.0
	var love: float = mind.bonds.state(mind.peer_of(t.target)).affection / 100.0
	return clampf(mind.boldness() * 1.3 + love - pf(&"grit", 1.0), 0.0, 1.2)


func enter() -> void:
	_bites = roundi(span(&"bites", Vector2(1.0, 3.0)))
	_back = 0.0
	_dodging = false
	_target = _aimed() if def.tier == BehaviourDef.Tier.ORDER else mind.threats.worst().node


func tick(delta: float) -> bool:
	if not _valid():
		return give_up() if def.tier == BehaviourDef.Tier.ORDER and not mind.order.has_meta(&"done") else false
	var at: Vector3 = _target.global_position
	gaze = MonsterTargets.center_of(_target)
	if _back > 0.0:
		_back -= delta
		if _dodging:
			var away: Vector3 = away_from(at, 4.0)
			if away.is_finite():
				_dodging = false
				body.go_to(away, &"run", 0.5)
		return _bites > 0 or _back > 0.0
	if not travel(at, &"run", mind.tuning.sacrifice_contact + MonsterTargets.radius_of(_target) * 0.5, delta):
		return true
	if not touches(at, mind.tuning.sacrifice_contact + 1.5):
		return false
	_bite(at)
	return true


func _bite(at: Vector3) -> void:
	_bites -= 1
	body.play(&"attack")
	body.speak(&"snarl")
	var hit := MonsterHit.create(mind.position(), at - mind.position(), pf(&"stun", 0.8),
			pf(&"flee", 4.0) if _bites <= 0 else 0.0, pf(&"knockback", 1.5))
	_target.call(&"apply_hit", hit)
	mind.fulfil()
	_back = 1.6
	_dodging = true
	body.halt()
	if mind.rng.randf() < pf(&"wound_chance", 0.35):
		mind.companion.hurt(pf(&"wound", 30.0), _target)


func _valid() -> bool:
	return is_instance_valid(_target) and _target.is_inside_tree() and not _target.is_queued_for_deletion()


## Monstre le plus proche du point visé ; rien de visé : la menace du moment.
func _aimed() -> Node3D:
	var point: Vector3 = mind.order.target_point
	var best: Node3D = mind.threats.worst().node if mind.threats.worst() != null else null
	var best_d: float = 8.0
	if point.is_finite():
		for m: Node3D in MonsterTargets.all(mind.companion.get_tree()):
			if m.global_position.distance_to(point) < best_d and mind.distance_to(m) < pf(&"range", 16.0) * 2.0:
				best = m
				best_d = m.global_position.distance_to(point)
	return best
