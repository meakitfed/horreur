class_name OrderDesk
extends RefCounted
## Réception des paroles (NpcListener.heard) : à qui parle-t-on, obéit-il, que touche une parole sans ordre.

## Aucun intérêt à attaquer un joueur : `attack` ne vise que des monstres (voir attack.gd), et cette confiance.
const MIN_TRUST: StringName = &"min_trust"

var _mind: CompanionMind
## Ordre entendu, en attente de réaction.
var _pending: Order
var _pending_in: float = 0.0


func _init(mind: CompanionMind) -> void:
	_mind = mind


func hear(u: Utterance, orders: Array[Order]) -> void:
	if _mind.dead or u.speaker == null:
		return
	var distance: float = _mind.position().distance_to(u.position)
	var concerned: bool = false
	var ordered: bool = false
	for o: Order in orders:
		if not heeds(o, distance):
			continue
		concerned = true
		if not o.is_order():
			_talk(o)
		elif not ordered and _mind.downed <= 0.0:
			ordered = true  # Un seul ordre par phrase : le plus sûr.
			_pending = o
			_pending_in = _mind.tuning.order_delay
	if concerned or distance < _mind.tuning.heed_range:
		_mind.watch(u.speaker, 3.0)


func tick(delta: float) -> void:
	if _pending == null:
		return
	_pending_in -= delta
	if _pending_in <= 0.0:
		var o: Order = _pending
		_pending = null
		if _mind.downed <= 0.0 and not _mind.dead:
			answer(o)


## Sans son nom, il ne se sent concerné que de près, ou si on le regarde, et plus on est loin, plus il faut être clair.
func heeds(o: Order, distance: float) -> bool:
	if o.named or o.utterance.kind == Utterance.WHISTLE:
		return true
	var t: CompanionTuning = _mind.tuning
	var reach: float = t.heed_range
	if _mind.people.looks_at_me(o.utterance.speaker, t.heed_look_angle):
		reach = t.heed_look_range
	return distance <= reach and o.confidence >= lerpf(t.heed_confidence.x, t.heed_confidence.y, distance / reach)


## Chance (0..1) qu'il obéisse à cet ordre.
func chance(o: Order) -> float:
	var r: OrderRule = _mind.def.order_rule(o.id)
	var peer: int = o.utterance.peer
	var state: BondState = _mind.bonds.state(peer)
	if r == null or state.trust < float(r.params.get(MIN_TRUST, 0.0)):
		return 0.0
	return _mind.obedience.decide(r, state.level, state.trust, _mind.masters.master == peer, o.named, o.confidence,
			_mind.position().distance_to(o.utterance.position), _mind.needs, _mind.personality)


## Obéit, ou refuse visiblement. Rend vrai s'il obéit.
func answer(o: Order) -> bool:
	_mind.obedience.note_asked(o.id)
	var rule: OrderRule = _mind.def.order_rule(o.id)
	var obeyed: bool = _mind.rng.randf() < chance(o) and not _overwhelmed(o, rule)
	if obeyed:
		_mind.accept(o, rule)
	elif _mind.threats.level() > 1:
		_refuse_in_danger(o)
	else:
		_mind.refusal = o
	_mind.companion.order_answered.emit(o.utterance.peer, o.id, obeyed)
	return obeyed


## Le danger décide déjà pour lui et il n'a pas le cran de tenir l'ordre : l'accepter resterait sans effet visible.
func _overwhelmed(o: Order, rule: OrderRule) -> bool:
	return rule != null and rule.behaviour != &"" and _mind.companion.brain.in_danger() and not _mind.holds_order(o)


## Pas le moment de bâiller : un regard, un gémissement, et il reste à ce qui le menace.
func _refuse_in_danger(o: Order) -> void:
	_mind.watch(o.utterance.speaker, 1.5)
	_mind.glance = 1.5
	if _mind.silent <= 0.0:
		_mind.companion.body.speak(&"whine")


## Paroles sans ordre : relation, humeur, apprentissage, nom.
func _talk(o: Order) -> void:
	var peer: int = o.utterance.peer
	match o.kind:
		OrderDef.Kind.PRAISE:
			_mind.obedience.praised()
			_mind.companion.apply_care(peer, &"praise")
		OrderDef.Kind.SCOLD:
			_mind.obedience.scolded()
			_mind.companion.apply_care(peer, &"scold")
			_mind.pleased = 0.0
		OrderDef.Kind.AFFECTION:
			_mind.companion.apply_care(peer, &"sweet")
		OrderDef.Kind.NAMING:
			if _mind.masters.master == peer and not o.target_word.is_empty():
				_mind.companion.rename(o.target_word)
				_mind.pleased = _mind.tuning.pleased_time
		OrderDef.Kind.CALL:
			_mind.watch(o.utterance.speaker, 6.0)
			if _mind.bonds.level(peer).allows_petting:
				_mind.pleased = maxf(_mind.pleased, 2.0)
