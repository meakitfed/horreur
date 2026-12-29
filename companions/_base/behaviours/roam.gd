extends Behaviour
## Se promène : autour de son meilleur ami ; sinon à distance prudente du joueur le plus proche, qui l'intrigue ;
## sinon autour de chez lui. params : ring (Vector2, m), curious_range (m), home_radius (m).

var _spot := Vector3.INF
var _sniff: float = 0.0


func score() -> float:
	return 1.0 if active else urge()


func enter() -> void:
	_sniff = -1.0
	var ring: Vector2 = p(&"ring", Vector2(2.5, 6.0))
	var center: Vector3 = mind.home
	var radius: float = mind.rng.randf_range(0.3, 1.0) * pf(&"home_radius", 10.0)
	var leader: Node3D = mind.leader()
	var near: PeopleSense.Person = mind.people.nearest(pf(&"curious_range", 28.0))
	if leader != null:
		center = leader.global_position
		radius = mind.rng.randf_range(ring.x, ring.y)
	elif near != null:
		center = near.node.global_position
		radius = mind.rng.randf_range(ring.x, ring.y) + mind.bonds.level(near.peer).personal_space
	# Reste de son côté : il ne traverse pas quelqu'un pour aller derrière lui.
	var dir: Vector3 = flat_dir(center, mind.position())
	if dir == Vector3.ZERO:
		dir = Vector3.FORWARD
	_spot = body.closest_point(center + dir.rotated(Vector3.UP, mind.rng.randf_range(-1.2, 1.2)) * radius)


func tick(delta: float) -> bool:
	if _sniff >= 0.0:
		_sniff -= delta
		return _sniff > 0.0
	if travel(_spot, &"trot" if flat(_spot) > 12.0 else &"walk", 0.5, delta):
		_sniff = body.play(&"sniff") if mind.rng.randf() < 0.6 else 0.1
	return true
