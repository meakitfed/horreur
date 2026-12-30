extends OrderBehaviour
## S'éloigne de quelqu'un ou de quelque chose, puis se retourne et regarde. params : from
## (&"crowd" : joueur trop près ou qui lui court dessus ; &"hurter" : ami qui l'a frappé ; &"speaker" : ordre
## « va-t'en » ; &"threat" : monstre), distance (m), pace, whine (bool), grit (ce qu'il supporte
## d'un monstre, en plus de sa hardiesse).

var _spot := Vector3.INF
var _again: float = 0.0


func score() -> float:
	match p(&"from", &"crowd") as StringName:
		&"speaker":
			return super()
		&"hurter":
			return 1.0 if mind.hurt_time > 0.0 and is_instance_valid(mind.hurt_by) else 0.0
		&"threat":
			return _panic()
	var who: PeopleSense.Person = _crowder(1.35 if active else 1.0)
	return 1.0 if who != null else 0.0


func enter() -> void:
	_spot = Vector3.INF
	_again = 0.0


func tick(delta: float) -> bool:
	var from: Vector3 = _danger()
	if not from.is_finite():
		return false
	var wanted: float = pf(&"distance", 8.0)
	_again -= delta
	if flat(from) < wanted and _again <= 0.0:
		var away: Vector3 = away_from(from, maxf(wanted - flat(from) + 2.0, 3.0))
		if away.is_finite():
			_again = 1.0
			_spot = away
		elif not _spot.is_finite():
			return true  # Il cherche encore par où.
	if bool(p(&"whine", false)):
		whine(delta, 2.5, 6.0)
	if _spot.is_finite() and not travel(_spot, p(&"pace", &"trot"), 0.6, delta):
		return true
	_spot = Vector3.INF
	gaze = from + Vector3.UP
	body.face(from)
	if flat(from) >= wanted * 0.8:
		mind.fulfil()
	return true


## Peur d'un monstre : quand la pression dépasse ce qu'il peut supporter.
func _panic() -> float:
	if mind.threats.level() < (2 if active else 3) or mind.holds_order():
		return 0.0
	return maxf(mind.threats.pressure() * 1.4 - mind.boldness() - pf(&"grit", 0.35), 0.0)


func _danger() -> Vector3:
	var node: Node3D = null
	match p(&"from", &"crowd") as StringName:
		&"speaker":
			node = speaker()
		&"hurter":
			node = mind.hurt_by if is_instance_valid(mind.hurt_by) else null
		&"threat":
			node = mind.threats.worst().node if mind.threats.worst() != null else null
		_:
			var who: PeopleSense.Person = _crowder(1.35)
			node = who.node if who != null else null
	return node.global_position if is_instance_valid(node) and node.is_inside_tree() else Vector3.INF


func _crowder(margin: float) -> PeopleSense.Person:
	for q: PeopleSense.Person in mind.people.all():
		if q.distance < mind.people.comfort(q) * margin:
			return q
	return null
