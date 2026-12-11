extends TestCase
## Le Grand Maigre dans son bac à sable, avec un joueur simulé (corps + lampe, sans script) :
## patrouille, ouïe, vue, traque, chasse, saisie, perte de trace.

const SANDBOX := preload("res://monsters/grand_maigre/sandbox/monster_sandbox.tscn")
const STEP: float = 1.0 / 120.0

var _tree: SceneTree
var _world: MonsterSandbox
var _monster: Monster
var _player: CharacterBody3D
var _light: SpotLight3D
var _caught: int = 0
var _detected: int = 0


func run(tree: SceneTree) -> void:
	_tree = tree
	await _test_patrol()
	await _test_hearing()
	await _test_sight_chase_and_catch()
	await _test_lose_trace()
	# Laisse au mixeur audio le temps de libérer les sons arrêtés (sinon fuite signalée à la sortie).
	for i: int in 10:
		OS.delay_msec(30)
		await _tree.process_frame


# --------------------------------------------------------------------------- tests

func _test_patrol() -> void:
	print("-- patrouille sur le navmesh")
	await _setup(Vector3(0.0, 0.1, -12.0), Vector3(-18.0, 0.1, 18.0), false)
	var travelled: float = 0.0
	var last: Vector3 = _monster.global_position
	var off_mesh: float = 0.0
	var states: Dictionary[String, bool] = {}
	for i: int in 12 * 120:
		await _tree.physics_frame
		travelled += Vector2(_monster.global_position.x - last.x, _monster.global_position.z - last.z).length()
		last = _monster.global_position
		states[_monster.get_state_name()] = true
		if i % 60 == 0:
			var on_mesh: Vector3 = _monster.closest_nav_point(_monster.global_position)
			var gap: float = Vector2(on_mesh.x - last.x, on_mesh.z - last.z).length()
			if gap > 0.7:
				print("    hors navmesh : ", last, " -> ", on_mesh, " frame ", i)
			off_mesh = maxf(off_mesh, gap)
	_check(travelled > 3.0, "la créature rôde (%.1f m parcourus)" % travelled)
	_check(off_mesh < 0.7, "elle reste sur le navmesh (écart max %.2f m)" % off_mesh)
	_check(states.has("WANDER"), "état WANDER visité (%s)" % ", ".join(states.keys()))
	_check(not states.has("STALK") and not states.has("CHASE"), "pas de détection d'un joueur caché et immobile")
	_check(_monster.global_position.y > -0.5 and _monster.global_position.y < 1.0, "pas de chute à travers le sol")
	await _teardown()


func _test_hearing() -> void:
	print("-- ouïe : sprint derrière un mur")
	await _setup(Vector3(0.0, 0.1, -5.0), Vector3(4.0, 0.1, 2.0), false)
	# Immobile, à l'écoute (sinon elle peut s'éloigner hors de portée avant le test).
	_monster.listen_time_min = 10.0
	_monster.listen_time_max = 10.0
	_monster.change_state(Monster.LISTEN)
	await _wait(0.5)
	var heard: bool = false
	var x: float = 4.0
	var dir: float = 1.0
	for i: int in 4 * 120:
		x += dir * 4.2 * STEP
		if x > 6.5 or x < 3.0:
			dir = -dir
		_player.global_position = Vector3(x, 0.1, 2.0)
		await _tree.physics_frame
		if _monster.state == Monster.INVESTIGATE:
			heard = true
			break
	_check(heard, "un sprint derrière le mur attire la créature (état %s)" % _monster.get_state_name())
	_check(not _monster.perception.can_see_player, "le mur bloque la vue")
	await _teardown()


func _test_sight_chase_and_catch() -> void:
	print("-- vue, traque, chasse, saisie")
	await _setup(Vector3(0.0, 0.1, -12.0), Vector3(-6.0, 0.1, -20.0), true)
	_aim_light_at_monster()
	var spotted: bool = await _wait_until(func() -> bool:
		return _monster.state == Monster.STALK or _monster.state == Monster.CHASE, 6.0)
	_check(spotted, "joueur vu à ~10 m avec la lampe (état %s, attention %.2f)" % [_monster.get_state_name(), _monster.perception.awareness])
	_check(_detected > 0, "signal player_detected émis")
	_check(_monster.get_presence() > 0.0, "présence ressentie > 0 (lampe qui vacille)")
	# Le joueur s'approche : la créature charge.
	var to_monster: Vector3 = (_monster.global_position - _player.global_position)
	to_monster.y = 0.0
	_player.global_position = _monster.global_position - to_monster.normalized() * 5.0
	_player.global_position.y = 0.1
	var charged: bool = await _wait_until(func() -> bool: return _monster.state == Monster.CHASE, 3.0)
	_check(charged, "trop près : la créature charge (état %s)" % _monster.get_state_name())
	var caught: bool = await _wait_until(func() -> bool: return _caught > 0, 10.0)
	_check(caught, "signal player_caught émis (distance %.1f m)" % _monster.distance_to_player())
	_check(not _player.is_physics_processing(), "joueur figé pendant la séquence")
	var recovered: bool = await _wait_until(func() -> bool: return _monster.state == Monster.RECOVER, 5.0)
	_check(recovered, "vue rendue puis la créature s'éloigne (état %s)" % _monster.get_state_name())
	_check(_player.is_physics_processing(), "joueur libéré après la séquence")
	await _teardown()


func _test_lose_trace() -> void:
	print("-- perte de trace derrière un mur")
	await _setup(Vector3(0.0, 0.1, -12.0), Vector3(-6.0, 0.1, -18.0), true)
	_monster.chase_memory = 0.0
	_aim_light_at_monster()
	await _wait_until(func() -> bool: return _monster.perception.can_see_player, 2.0)
	_monster.change_state(Monster.CHASE)
	await _wait(0.8)
	# Le joueur disparaît derrière le mur de séparation, immobile et silencieux.
	_light.visible = false
	_player.global_position = Vector3(-15.0, 0.1, 12.0)
	var searching: bool = await _wait_until(func() -> bool: return _monster.state == Monster.SEARCH, 8.0)
	_check(searching, "trace perdue : la créature fouille (état %s)" % _monster.get_state_name())
	_check(not _monster.perception.can_see_player, "le joueur n'est plus visible")
	var lost_at: Vector3 = _monster.perception.last_known_position
	_check(lost_at.distance_to(Vector3(-6.0, 0.1, -18.0)) < 3.0, "fouille autour de la dernière position connue")
	await _teardown()


# --------------------------------------------------------------------------- outils

func _setup(monster_pos: Vector3, player_pos: Vector3, flashlight_on: bool) -> void:
	_caught = 0
	_detected = 0
	_world = SANDBOX.instantiate() as MonsterSandbox
	_world.spawn_player = false
	var monster_node: Monster = _world.get_node(^"Monster") as Monster
	monster_node.position = monster_pos
	_tree.root.add_child(_world)
	_monster = _world.monster
	_player = CharacterBody3D.new()
	_player.set_script(_sim_player_script())
	_player.name = &"SimPlayer"
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.75
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.875
	_player.add_child(col)
	_light = SpotLight3D.new()
	_light.position = Vector3(0.2, 1.4, 0.0)
	_light.light_energy = 10.0
	_light.spot_range = 30.0
	_light.spot_angle = 26.0
	_light.visible = flashlight_on
	_player.add_child(_light)
	_player.add_to_group(&"player")
	_world.add_child(_player)
	_player.global_position = player_pos
	_monster.player_caught.connect(func(_p: Node3D) -> void: _caught += 1)
	_monster.player_detected.connect(func(_p: Node3D) -> void: _detected += 1)
	await _wait_until(func() -> bool: return _monster.nav_ready(), 2.0)
	_monster.locomotion.snap_feet()


## Script vide avec _physics_process, pour vérifier que la séquence d'attaque fige puis libère le joueur.
func _sim_player_script() -> GDScript:
	var script := GDScript.new()
	script.source_code = "extends CharacterBody3D

func _physics_process(_delta: float) -> void:
	pass
"
	script.reload()
	return script


func _teardown() -> void:
	_world.queue_free()
	await _tree.process_frame
	await _tree.process_frame


func _aim_light_at_monster() -> void:
	var target: Vector3 = _monster.global_position + Vector3.UP * 1.1
	_light.look_at(target, Vector3.UP)


func _wait(seconds: float) -> void:
	for i: int in int(seconds * 120.0):
		await _tree.physics_frame


func _wait_until(condition: Callable, timeout: float) -> bool:
	for i: int in int(timeout * 120.0):
		var ok: bool = condition.call()
		if ok:
			return true
		await _tree.physics_frame
	var final_ok: bool = condition.call()
	return final_ok


func _check(condition: bool, message: String) -> void:
	print("  %s %s" % ["ok   " if condition else "ÉCHEC", message])
	check(condition, message)
