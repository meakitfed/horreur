extends OrderBehaviour
## Suit quelqu'un sans lui coller aux talons : il vise une ancre qui change sans cesse de place autour de lui
## (devant, à côté, derrière), s'arrête renifler, puis rattrape. Étage « vie » : son maître, quand il s'éloigne ;
## étage « ordre » (follow_order, sneak) : celui qui l'a demandé, de plus près et sans flâner.
## params : leash (Vector2, m), ring (Vector2, m), style (Vector2, s entre deux changements de place),
## sniff (Vector2, s entre deux arrêts ; 0 : jamais), pace (allure imposée).

enum Side { AHEAD, BESIDE, BEHIND }

var _leash: float = 5.0
var _side := Side.BEHIND
var _turn: float = 0.0
var _radius: float = 3.0
var _style_in: float = 0.0
var _sniff_in: float = 0.0
var _pause: float = 0.0
var _heading := Vector3.FORWARD
var _spot := Vector3.INF
var _spot_in: float = 0.0
var _settled: float = 0.0


func score() -> float:
	if def.tier == BehaviourDef.Tier.ORDER:
		return super()
	var who: PeopleSense.Person = mind.people.of(mind.leader())
	if who == null:
		return 0.0
	if active:
		return 1.0
	if who.distance > _leash:
		return 1.0 + minf((who.distance - _leash) * 0.1, 2.0)
	return 0.8 if who.speed() > 0.8 and who.distance > 2.5 else 0.0


func enter() -> void:
	var sniff: Vector2 = p(&"sniff", Vector2.ZERO)
	_sniff_in = mind.rng.randf_range(sniff.x, sniff.y)
	_style_in = 0.0
	_pause = 0.0
	_settled = 0.0
	_spot_in = 0.0


func tick(delta: float) -> bool:
	var ordered: bool = def.tier == BehaviourDef.Tier.ORDER
	var who: PeopleSense.Person = mind.people.of(speaker() if ordered else mind.leader())
	if who == null:
		return false
	if _pause > 0.0:
		_pause -= delta
		if _pause > 0.0 and who.distance < 14.0:
			return true
	if who.speed() > 0.4:
		_heading = flat_dir(Vector3.ZERO, who.velocity)
	elif _heading == Vector3.ZERO:
		_heading = -who.node.global_basis.z
	_choose_side(delta, who)
	if _wants_sniff(delta, who):
		return true
	_spot_in -= delta
	if _spot_in <= 0.0:
		_spot_in = 0.25
		var ahead: Vector3 = who.velocity * 0.7
		var spot: Vector3 = who.node.global_position + Vector3(ahead.x, 0.0, ahead.z) + _heading.rotated(Vector3.UP, _turn) * _radius
		_spot = body.closest_point(spot)
	var there: bool = travel(_spot, _pace(who), 0.7, delta)
	_settled = _settled + delta if who.still > 0.0 and (there or who.distance < _leash) else 0.0
	if there and ordered and _settled > 0.5:
		mind.fulfil()
	if _settled < 1.5:
		return true
	if ordered:
		body.pose(&"lie" if _pace(who) == &"crawl" else (&"sit" if _settled > 5.0 else &""))
		return true
	return false


func exit() -> void:
	super()
	var leash: Vector2 = p(&"leash", Vector2(3.5, 8.0))
	_leash = mind.rng.randf_range(leash.x, leash.y)


## Nouvelle place de temps en temps ; il ne passe devant que quelqu'un qui marche.
func _choose_side(delta: float, who: PeopleSense.Person) -> void:
	_style_in -= delta
	if _style_in > 0.0:
		return
	_style_in = span(&"style", Vector2(4.0, 10.0))
	var ring: Vector2 = p(&"ring", Vector2(1.6, 5.5))
	_radius = mind.rng.randf_range(ring.x, ring.y)
	var roll: float = mind.rng.randf()
	_side = Side.BEHIND if roll < 0.35 else (Side.BESIDE if roll < 0.65 else Side.AHEAD)
	if who.speed() < 0.5 and _side == Side.AHEAD:
		_side = Side.BESIDE
	match _side:
		Side.AHEAD:
			_turn = mind.rng.randf_range(-0.6, 0.6)
		Side.BESIDE:
			_turn = mind.rng.randf_range(1.2, 1.9) * (1.0 if mind.rng.randf() < 0.5 else -1.0)
		Side.BEHIND:
			_turn = PI + mind.rng.randf_range(-0.7, 0.7)


func _wants_sniff(delta: float, who: PeopleSense.Person) -> bool:
	if p(&"sniff", Vector2.ZERO) == Vector2.ZERO or who.distance > 9.0 or mind.threats.level() > 0:
		return false
	_sniff_in -= delta
	if _sniff_in > 0.0:
		return false
	_sniff_in = span(&"sniff", Vector2(8.0, 25.0))
	body.halt()
	_pause = body.play(&"sniff" if mind.rng.randf() < 0.85 else &"shake")
	return true


func _pace(who: PeopleSense.Person) -> StringName:
	var forced: StringName = p(&"pace", &"")
	if forced != &"":
		return forced
	var left: float = flat(_spot)
	if left > 10.0 or (who.speed() > 3.0 and left > 2.0):
		return &"run"
	return &"trot" if left > 3.0 or who.speed() > 1.6 else &"walk"
