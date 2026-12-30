class_name PeopleSense
extends RefCounted
## Ce qu'il perçoit des joueurs : distance, vue, allure, regard. Décide aussi de l'accueil à la vue de
## chacun (aboiement, grognement : chances du palier), avec une recharge par joueur.

const EYE := 0.5
const CHEST := 1.2
const LOOK_FROM := 1.6


class Person:
	var node: Node3D
	var peer: int = 0
	var distance: float = INF
	var velocity := Vector3.ZERO
	## Vitesse (m/s) à laquelle il se rapproche.
	var approach: float = 0.0
	## Secondes immobile (0 : en marche).
	var still: float = 0.0
	var visible: bool = false
	## Secondes hors de vue ; INF : jamais vu.
	var absent: float = INF
	## Secondes avant de pouvoir être accueilli de nouveau ; idem pour « il me fonce dessus ».
	var recharge: float = 0.0
	var chase_recharge: float = 0.0
	var last := Vector3.INF

	func speed() -> float:
		return Vector2(velocity.x, velocity.z).length()


## Un joueur vient d'être aperçu : ce que le compagnon fera de cette rencontre.
class Sighting:
	var node: Node3D
	var peer: int
	var greeting: StringName
	var bark: bool = false
	var growl: bool = false
	## Rencontre oubliée si rien ne l'a traitée.
	var left: float = 3.0

	func _init(p_node: Node3D, p_peer: int, p_greeting: StringName) -> void:
		node = p_node
		peer = p_peer
		greeting = p_greeting


var _mind: CompanionMind
var _people: Dictionary[int, Person] = {}


func _init(mind: CompanionMind) -> void:
	_mind = mind


## Joueurs présents ; un joueur parti depuis le dernier passage n'en est plus.
func all() -> Array[Person]:
	var out: Array[Person] = []
	for p: Person in _people.values():
		if is_instance_valid(p.node) and p.node.is_inside_tree():
			out.append(p)
	return out


func of(p: Node3D) -> Person:
	return _people.get(_mind.peer_of(p)) if p != null else null


## Joueurs qui comptent comme présence calme : pair -> distance. Celui qui lui court dessus n'en est pas.
func near() -> Dictionary:
	var out: Dictionary = {}
	for p: Person in all():
		if not charges(p):
			out[p.peer] = p.distance
	return out


func nearest(range_max: float) -> Person:
	var best: Person = null
	for p: Person in all():
		if p.distance < range_max and (best == null or p.distance < best.distance):
			best = p
	return best


func charges(p: Person) -> bool:
	var t: CompanionTuning = _mind.tuning
	return p.distance < t.charge_range and p.approach > t.charge_speed and p.speed() > t.charge_speed


## Distance (m) sous laquelle ce joueur le gêne : palier, moins s'il reste immobile, sans limite s'il fonce.
func comfort(p: Person) -> float:
	var space: float = _mind.bonds.level(p.peer).personal_space
	if space > 0.0 and charges(p):
		return _mind.tuning.charge_range
	return space * (_mind.tuning.still_comfort if p.still > _mind.tuning.still_time else 1.0)


## Ce joueur regarde le compagnon.
func looks_at_me(p: Node3D, angle: float) -> bool:
	var head: Node3D = p.get_node_or_null(^"Head") as Node3D
	var eye: Node3D = head if head != null else p
	var from: Vector3 = eye.global_position if head != null else p.global_position + Vector3.UP * LOOK_FROM
	var to: Vector3 = _mind.position() + Vector3.UP * EYE - from
	return rad_to_deg((-eye.global_basis.z).angle_to(to)) < angle


func tick(delta: float) -> void:
	var t: CompanionTuning = _mind.tuning
	var alive: Dictionary[int, bool] = {}
	for node: Node3D in _mind.players():
		var peer: int = _mind.peer_of(node)
		alive[peer] = true
		if not _people.has(peer):
			_people[peer] = Person.new()
			_people[peer].peer = peer
		var p: Person = _people[peer]
		p.node = node
		_move(p, delta)
		p.recharge -= delta
		p.chase_recharge -= delta
		p.visible = p.distance < t.near_sense or (p.distance < t.sight_range and clear_view(node.global_position + Vector3.UP * CHEST))
		_meet(p, delta)
		if charges(p) and p.chase_recharge <= 0.0 and not _mind.bonds.level(peer).protects and _mind.downed <= 0.0:
			p.chase_recharge = t.chased_cooldown
			_mind.companion.apply_care(peer, &"chased")
	for peer: int in _people.keys():
		if not alive.has(peer):
			_people.erase(peer)
	if _mind.sighting != null:
		_mind.sighting.left -= delta
		if _mind.sighting.left <= 0.0 or not is_instance_valid(_mind.sighting.node):
			_mind.sighting = null


## Rien de solide entre ses yeux et ce point (joueurs et monstres ne cachent pas).
func clear_view(point: Vector3) -> bool:
	var root: Companion = _mind.companion
	var q := PhysicsRayQueryParameters3D.create(root.global_position + Vector3.UP * EYE, point, 1, root.body.mover.ignored)
	return root.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Tirage à la vue d'un joueur.
func meet(peer: int, node: Node3D) -> Sighting:
	var level: BondLevel = _mind.bonds.level(peer)
	var s := Sighting.new(node, peer, level.greeting)
	var vocal: Vector2 = _mind.tuning.vocal_bark
	s.bark = _mind.rng.randf() < level.bark_chance * lerpf(vocal.x, vocal.y, _mind.personality.get_trait(&"vocal"))
	s.growl = _mind.rng.randf() < level.growl_chance
	if _mind.silent > 0.0:
		s.bark = false
		s.growl = false
	return s


func _move(p: Person, delta: float) -> void:
	var at: Vector3 = p.node.global_position
	var distance: float = at.distance_to(_mind.position())
	p.velocity = (at - p.last) / delta if p.last.is_finite() else Vector3.ZERO
	var toward: Vector3 = _mind.position() - at
	p.approach = p.velocity.dot(toward.normalized())
	p.still = p.still + delta if p.speed() < 0.25 else 0.0
	p.distance = distance
	p.last = at


## Aperçu après une absence, ou inconnu toujours là : une rencontre.
func _meet(p: Person, delta: float) -> void:
	if not p.visible:
		p.absent += delta
		return
	var back: bool = p.absent >= _mind.tuning.sight_forget
	p.absent = 0.0
	if p.recharge > 0.0 or not (back or not _mind.bonds.level(p.peer).allows_petting):
		return
	p.recharge = _mind.tuning.sight_cooldown
	if _mind.downed <= 0.0 and not _mind.dead:
		_mind.sighting = meet(p.peer, p.node)
