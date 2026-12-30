extends "res://tests/companion_body_case.gd"
## Décor des tests du cerveau : grand sol plat navigable, joueurs factices (nommés par pair), un vrai chien.

const DEF: CompanionDef = preload("res://companions/dog/dog.tres")
const MONSTER := preload("res://tests/minimal_monster/minimal_monster.tscn")

var dog: Companion
var players: Node3D
var _usec: int = 0
var _ticks: int = 0


## Monstre factice, toujours au même degré de menace que sa distance ; note les bruits entendus et les coups.
class Beast extends Node3D:
	var noises: int = 0
	var hits: Array[MonsterHit] = []
	func _init() -> void: add_to_group(MonsterHit.GROUP)
	func apply_hit(hit: MonsterHit) -> bool:
		hits.append(hit)
		return true
	func alert_to(_at: Vector3, _strength: float) -> void: noises += 1


func _open_brain(tree: SceneTree, rng_seed: int = 5) -> void:
	_tree = tree
	_orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_nodes = tree.get_node_count()
	_world = Node3D.new()
	tree.root.add_child(_world)
	_ground()
	players = Node3D.new()
	_world.add_child(players)
	_flat_navmesh()
	await _new_dog(rng_seed)


## Remplace le chien par un neuf, au centre (relations oubliées).
func _new_dog(rng_seed: int, game: SurvivalGame = null) -> void:
	if dog != null and is_instance_valid(dog):
		_world.remove_child(dog)
		dog.free()
	dog = Companion.create(DEF, players, game)
	dog.rng.seed = rng_seed
	dog.dog_name = "Rex"
	_world.add_child(dog)
	_dog = dog
	_body = dog.body
	var ok: bool = await wait_real(_tree, func() -> bool: return _body.mover.nav_ready(), 10.0)
	check(ok, "navmesh de test non prêt")


func _flat_navmesh() -> void:
	NavigationStep.setup_map(_world.get_world_3d().navigation_map)
	var nm: NavigationMesh = NavigationStep.new_navmesh()
	var verts := PackedVector3Array()
	for z: int in 9:
		for x: int in 9:
			verts.append(Vector3(x * 10 - 40, 0, z * 10 - 40))
	nm.vertices = verts
	for z: int in 8:
		for x: int in 8:
			var i: int = z * 9 + x
			nm.add_polygon(PackedInt32Array([i, i + 1, i + 10, i + 9]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	_world.add_child(region)


func _player(peer: int, at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = str(peer)
	p.add_to_group(&"player")
	var head := Node3D.new()
	head.name = &"Head"
	head.position.y = 1.6
	p.add_child(head)
	players.add_child(p)
	p.global_position = at
	return p


func _clear_players() -> void:
	for p: Node in players.get_children():
		players.remove_child(p)
		p.free()


## Pose la relation d'un joueur à un palier, un peu au-dessus de ses seuils.
func _bond(peer: int, level: StringName, affection: float = NAN) -> void:
	var i: int = DEF.level_index(level)
	var l: BondLevel = DEF.levels[i]
	var s: BondState = dog.mind.bonds.state(peer)
	s.affection = (l.min_affection + 6.0 if i > 0 else -50.0) if is_nan(affection) else affection
	s.trust = l.min_trust + 6.0
	s.familiarity = l.min_familiarity + 6.0
	s.floor = maxf(s.affection, 0.0)
	s.trust_floor = s.trust
	s.level = i


func _make_master(peer: int, level: StringName = &"intime") -> void:
	_bond(peer, level)
	dog.mind.bonds.state(peer).care = 80.0
	dog.mind.masters._set_master(peer)
	dog.mind.sighting = null
	dog.mind.people.tick(0.2)
	for q: PeopleSense.Person in dog.mind.people.all():
		q.recharge = 60.0
	dog.mind.sighting = null


func _trait(id: StringName, value: float) -> void:
	dog.mind.personality._values[id] = value


## Avance de n secondes de jeu, en appelant each à chaque image (s'il rend vrai, on arrête : vrai).
func _run(seconds: float, each := Callable()) -> bool:
	for i: int in int(seconds / DT):
		await _tree.physics_frame
		_usec += dog.brain_usec
		_ticks += 1
		if each.is_valid() and bool(each.call()):
			return true
	return false


func _doing(ids: Array) -> Callable:
	return func() -> bool: return ids.has(dog.activity())


func _utter(text: String, who: Node3D, kind: StringName = Utterance.TEXT, aim := Vector3.INF) -> Utterance:
	var u: Utterance = Utterance.create(text, kind)
	u.peer = int(String(who.name))
	u.speaker = who
	u.position = who.global_position + Vector3.UP * 1.6
	u.aim_point = aim
	u.radius = 60.0
	return u


## Dit une phrase au chien ; obey : force la réponse (le hasard de l'obéissance est testé à part).
func _say(text: String, who: Node3D, obey: bool = true, aim := Vector3.INF) -> void:
	var u: Utterance = _utter(text, who, Utterance.TEXT, aim)
	if obey:
		var orders: Array[Order] = OrderParser.parse(u, dog.listener.order_set, dog.listener.names)
		if orders.is_empty() or DEF.order_rule(orders[0].id) == null:
			check(false, "« %s » : pas d'ordre" % text)
			return
		dog.mind.accept(orders[0], DEF.order_rule(orders[0].id))
	else:
		dog.listener.hear(u)


func _beast(at: Vector3) -> Beast:
	var b := Beast.new()
	_world.add_child(b)
	b.global_position = at
	return b


## Un vrai Monster immobile, cerveau arrêté : le test pose son état.
func _monster(at: Vector3) -> Monster:
	var m: Monster = MONSTER.instantiate() as Monster
	_world.add_child(m)
	m.global_position = at
	m.set_physics_process(false)
	m.perception.set_physics_process(false)
	return m
