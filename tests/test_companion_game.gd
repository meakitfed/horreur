extends TestCase
## Le chien dans la vraie partie (main.tscn, graine 1), de bout en bout : rien pendant l'intro, apparition,
## nourri, ami puis maître, suivi sur 40 m, « assis » par SpeechBus, alerte devant le Grand Maigre, sacrifice qui
## interrompt une saisie, bandage ; puis fin de partie. (Touche G : test_main.)

const SEED := 1
const DT := 1.0 / 120.0

var _tree: SceneTree
var _main: Node3D
var _world: World
var _game: SurvivalGame
var _dogs: CompanionGame
var _dog: Companion
var _player: CharacterBody3D
var _said := PackedStringArray()


func run(tree: SceneTree) -> void:
	_tree = tree
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	_main.set(&"world_seed", SEED)
	tree.root.add_child(_main)
	_world = _main.get_node(^"World")
	_game = _main.get_node(^"Survival")
	_dogs = _main.get_node(^"Companions")
	_dogs.rng.seed = 11
	_player = _main.get(&"local_player")
	_game.items.message.connect(func(t: String) -> void: _said.append(t))
	# Ni monstre de hasard, ni faim, ni soleil : seulement le chien et le Grand Maigre.
	_game.director.process_mode = Node.PROCESS_MODE_DISABLED
	(_main.get(&"_pm_spawner") as PMSpawner).auto_spawn = false
	check(_main.get_node_or_null(^"Speech") is SpeechBus, "SpeechBus absent de la partie")
	await _wait_world(true)
	for m: Monster in _world.ctx.monsters:
		_freeze(m)
	await _test_spawn()
	if _dog != null:
		await _test_feed()
		await _test_master()
		await _test_follow()
		await _test_sit()
		await _test_alert()
		await _test_sacrifice()
		await _test_end()
	_main.queue_free()
	await tree.process_frame
	await tree.process_frame


func _wait_world(intro: bool = false) -> void:
	var early: bool = false
	while _world.busy or _world.ctx == null or bool(_main.call(&"in_van")):
		early = early or (intro and _world.busy and _dogs.first() != null)
		await _tree.process_frame
	check(not early, "chien présent pendant l'intro")


func _run(seconds: float, until := Callable()) -> bool:
	for i: int in int(seconds / DT):
		await _tree.physics_frame
		if until.is_valid() and bool(until.call()):
			return true
	return false


func _heard(text: String) -> bool:
	for t: String in _said:
		if t.contains(text):
			return true
	return false


## Monstre immobile et sourd ; le test pose son état.
func _freeze(m: Monster) -> void:
	m.perception.enabled = false
	m.set_physics_process(false)
	m.global_position += Vector3(0, -80, 0)


func _on_nav(at: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_main.get_world_3d().navigation_map, at)


func _put(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO


func _test_spawn() -> void:
	check(await wait_real(_tree, func() -> bool: return _dogs.first() != null, 20.0), "aucun chien après la descente")
	_dog = _dogs.first()
	if _dog == null:
		return
	await _run(0.5)
	var at: Vector3 = _dog.global_position
	var away: float = at.distance_to(_world.ctx.spawn.origin)
	var ground: float = _world.ctx.height.sample(Vector2(at.x, at.z))
	print("    %s apparaît à %.0f m" % [_dog.dog_name, away])
	check(_dogs.companions.size() == 1 and _dog.def.names.has(_dog.dog_name), "un seul chien, avec un nom")
	check(away > 25.0 and away < 62.0, "apparu à %.0f m" % away)
	check(absf(at.y - ground) < 0.8 and _game.shelter.house_at(at) == null, "apparu dans une maison ou une mine : %s, sol %.1f" % [at, ground])
	check(at.distance_to(_on_nav(at)) < 0.6 and _dog.is_on_floor(), "hors du navmesh ou en l'air")


## Il ne le connaît pas : la nourriture se pose devant lui.
func _test_feed() -> void:
	_put(_on_nav(_dog.global_position + Vector3(1.6, 0, 0)))
	_dog.mind.needs.add(&"hunger", 1.0)
	var inv: Inventory = _game.items.inventory_of(1)
	inv.selected = 0
	inv.slots[0] = ItemStack.new(&"croquettes")
	_game.items.inventory_changed(1)
	var fed: Array[bool] = [false]
	_dog.cared.connect(func(peer: int, e: CareEvent) -> void: fed[0] = fed[0] or (peer == 1 and [&"feed_ground", &"treat", &"feed"].has(e.id)))
	var care: CompanionCare = _dog.get_node(^"Care")
	check(care.perform(1, CareRules.PLACE), "poser des croquettes devant lui : refusé")
	_put(_on_nav(_player.global_position + (_player.global_position - _dog.global_position).normalized() * 8.0))
	check(await _run(40.0, func() -> bool: return fed[0]), "il ne mange pas : %s à %.1f m" % [_dog.activity(), _dog.global_position.distance_to(_player.global_position)])


## Le temps passé ensemble est accéléré ; tout le reste passe par les vrais soins.
func _test_master() -> void:
	_put(_on_nav(_dog.global_position + Vector3(2.5, 0, 0)))
	for i: int in 24:  # Six minutes près de lui.
		_dog.mind.bonds.tick(15.0, {1: 2.5})
	check(_dog.mind.bonds.level(1).protects, "REL-7 : l'habituation seule ne suffit pas à devenir ami")
	for i: int in 3:
		for care: StringName in [&"feed", &"pet", &"play", &"heal", &"praise"] as Array[StringName]:
			_dog.apply_care(1, care)
	_dog.mind.bonds.tick(0.0, {})
	check(_dog.mind.bonds.level(1).id == &"ami" or _dog.mind.bonds.level(1).id == &"intime", "pas ami : %s" % [_dog.mind.bonds.state(1).to_dict()])
	check(_heard("votre ami"), "amitié non dite : %s" % [_said])
	check(await _run(15.0, func() -> bool: return _dog.mind.masters.master == 1), "pas de maître")
	check(_heard("son maître"), "maître non dit")


## CMP-1 : 40 m de chemin, au pas de course.
func _test_follow() -> void:
	var here: Array[Node3D] = []
	var goal: Vector3 = CompanionSpawnPoint.find(_main.get_world_3d(), _world.ctx, _player.global_position, Vector2(40, 60), here, _dogs.rng)
	check(goal.is_finite(), "nulle part où marcher")
	if not goal.is_finite():
		return
	var path: PackedVector3Array = NavigationServer3D.map_get_path(_main.get_world_3d().navigation_map, _player.global_position, goal, true)
	var from: Vector3 = _dog.global_position
	var walked: float = 0.0
	var worst: float = 0.0
	var cost: int = 0
	var steps: int = 0
	var i: int = 1
	var at: Vector3 = path[0]
	while walked < 40.0 and i < path.size():
		await _tree.physics_frame
		var next: Vector3 = at.move_toward(path[i], 2.6 * DT)
		walked += next.distance_to(at)
		at = next
		_put(at)
		if at.is_equal_approx(path[i]):
			i += 1
		worst = maxf(worst, _dog.global_position.distance_to(at))
		cost += _dog.body.usec + _dog.brain_usec
		steps += 1
	var close: bool = await _run(8.0, func() -> bool: return _dog.global_position.distance_to(at) < 7.0)
	print("    suivi sur %.0f m : au plus à %.1f m, parti de %.0f m" % [walked, worst, from.distance_to(_dog.global_position)])
	var each: float = cost / 1000.0 / maxi(steps, 1)
	print("    corps et cerveau en marche, vrai navmesh : %.2f ms par image physique" % each)
	check(each < 0.5, "chien trop cher : %.2f ms par image (TEC-4)" % each)
	check(walked >= 39.9, "chemin trop court : %.0f m" % walked)
	check(close and worst < 22.0, "ne suit pas : %.1f m à la fin, %.1f m au pire (%s)" % [_dog.global_position.distance_to(at), worst, _dog.activity()])


func _test_sit() -> void:
	var bus: SpeechBus = _main.get_node(^"Speech")
	var ok: bool = false
	for i: int in 4:  # Il a le droit de refuser.
		check(bus.say("%s, assis !" % _dog.dog_name, Utterance.TEXT), "parole refusée")
		ok = await _run(4.0, func() -> bool: return _dog.activity() == &"hold_pose" and _dog.body.animator.get_pose() == &"sit")
		if ok:
			break
	check(ok, "« assis » jamais obéi : %s" % _dog.activity())
	_dog.mind.clear_order()
	# Un choc d'arme près de lui, au calme (CMP-9).
	_game.weapons.impact.emit(_dog.global_position + Vector3(2, 0, 0), null)
	check(await _run(0.6, func() -> bool: return _dog.activity() == &"startle"), "un coup à 2 m ne le fait pas sursauter : %s" % _dog.activity())
	await _run(3.0, func() -> bool: return _dog.activity() != &"startle")


## DAN-1 : senti à 15 m ; son corps pointe la menace, il gronde.
func _test_alert() -> void:
	check(not _world.ctx.monsters.is_empty(), "pas de Grand Maigre")
	var m: Monster = _world.ctx.monsters[0]
	var said: Array[StringName] = []
	_dog.body.spoke.connect(func(s: StringName, _n: float) -> void: said.append(s))
	m.global_position = _dog.global_position + Vector3(0, 0, 15)
	check(await _run(6.0, func() -> bool: return _dog.mind.threats.level() >= 2 and (said.has(&"growl") or said.has(&"bark") or said.has(&"snarl"))),
			"Grand Maigre à 15 m : degré %d, voix %s" % [_dog.mind.threats.level(), said])
	check(_dog.body.modifier.look_weight == 1.0 and _dog.body.modifier.look_point.distance_to(MonsterTargets.center_of(m)) < 1.0, "il ne regarde pas la menace")


## DAN-5, DAN-6 : la saisie du vrai joueur s'arrête net, sa vue lui revient ; le chien gît, un bandage le sauve.
func _test_sacrifice() -> void:
	var m: Monster = _world.ctx.monsters[0]
	var s: BondState = _dog.mind.bonds.state(1)
	s.affection = 95.0
	s.trust = 95.0
	s.familiarity = 95.0
	_dog.mind.bonds.tick(0.0, {})
	check(_dog.mind.bonds.level(1).id == &"intime" and _dog.mind.masters.master == 1, "maître intime")
	_dog.body.teleport(_on_nav(_player.global_position + Vector3(0, 0, 6)), 0.0)
	m.global_position = _player.global_position - Vector3(0, 0, 1.5)
	await physics_frames(_tree, 2)
	m.locomotion.snap_feet()
	var saved: Array[int] = []
	_dog.sacrificed.connect(func(peer: int, _m: Node3D) -> void: saved.append(peer))
	m.change_state(Monster.ATTACK)
	check(m.attack.active and not _player.is_physics_processing(), "saisie non commencée")
	var done: bool = await _run(3.0, func() -> bool: return _dog.is_downed())
	check(done and saved == ([1] as Array[int]), "pas de sacrifice : %s à %.1f m" % [_dog.activity(), _dog.global_position.distance_to(m.global_position)])
	check(not m.attack.active and m.state == Monster.HIT, "saisie non interrompue : %s" % m.state)
	await _run(0.3)
	check(_player.is_physics_processing() and _main.get_viewport().get_camera_3d() == _player.get_node(^"Head/Camera3D"), "joueur non rendu à lui-même")
	check(_heard("pour vous sauver") and _heard("gravement blessé"), "sacrifice non dit : %s" % [_said])
	m.global_position += Vector3(0, -80, 0)
	m.set_physics_process(false)
	_put(_on_nav(_dog.global_position + Vector3(1.2, 0, 0)))
	var inv: Inventory = _game.items.inventory_of(1)
	inv.slots[0] = ItemStack.new(&"bandage")
	_game.items.inventory_changed(1)
	check((_dog.get_node(^"Care") as CompanionCare).perform(1, CareRules.HEAL), "bandage refusé")
	await _run(1.0)
	check(not _dog.is_downed() and not _dog.is_dead() and _dog.body.limping, "le bandage ne le sauve pas")


## Le dernier joueur meurt : partie finie, tout s'arrête.
func _test_end() -> void:
	_game.run.kill(1)
	await _run(0.2)
	check(_game.run.is_over and not _dog.can_process(), "partie finie : le chien tourne encore")
