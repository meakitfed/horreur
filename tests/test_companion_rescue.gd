extends "res://tests/companion_brain_case.gd"
## CMP-7, CMP-8 : ce qui l'arrête pour de bon finit toujours par un retour discret près de celui qu'il suit (porte
## refermée, morceau de navmesh isolé, « suis-moi » en cours) ; jamais quand un ordre le retient, ni tout près.


func run(tree: SceneTree) -> void:
	await _open_brain(tree)
	await _test_door(false)
	await _test_door(true)
	await _test_held()
	await _test_island()
	await _close()


## Porte fermée entre lui et son maître, dos tourné à 18 m.
func _shut(rng_seed: int) -> HouseDoor:
	await _new_dog(rng_seed)
	_player(2, Vector3(0, 0, -18))
	_make_master(2)
	var door := HouseDoor.new()
	door.setup(Transform3D(Basis.IDENTITY, Vector3(-6, 0, -1.5)), 1.0, Vector3(12.0, 2.0, 0.04), 1.0, 0.0, 1)
	_world.add_child(door)
	return door


func _test_door(ordered: bool) -> void:
	var door: HouseDoor = await _shut(71)
	if ordered:
		_say("Rex suis-moi", players.get_child(0) as Node3D)
	var seen: Dictionary[StringName, bool] = {}
	var back: bool = await _run(50.0, func() -> bool:
		seen[dog.activity()] = true
		return dog.global_position.z < -3.0)
	check(back, "porte refermée%s : toujours derrière après 50 s (%s)" % [", « suis-moi »" if ordered else "", dog.activity()])
	check(ordered or seen.has(&"door"), "ne gratte pas à la porte : %s" % [seen.keys()])
	# Le maître juste derrière la porte : il attend, sans être déplacé.
	dog.mind.clear_order()
	_body.teleport(Vector3.ZERO, 0.0)
	(players.get_child(0) as Node3D).global_position = Vector3(0, 0, -7)
	check(not await _run(40.0, func() -> bool: return _flat(Vector3.ZERO) > 6.0), "déplacé alors que son maître est à côté")
	_clear_players()
	door.free()


## « Reste » : il ne le rejoint pas, même coincé.
func _test_held() -> void:
	var door: HouseDoor = await _shut(72)
	await _run(2.0)
	_say("Rex reste", players.get_child(0) as Node3D)
	_body.mover.door = door
	check(not await _run(40.0, func() -> bool: return dog.global_position.z < -3.0), "« reste » rompu par le sauvetage")
	_clear_players()
	door.free()


## Morceau de navmesh sans lien avec celui de son maître : ramené du bon côté.
func _test_island() -> void:
	_box(Vector3(10, 1, 10), Transform3D(Basis.IDENTITY, Vector3(60, -0.5, 0)))
	var nm: NavigationMesh = NavigationStep.new_navmesh()
	nm.vertices = PackedVector3Array([Vector3(57, 0, -3), Vector3(63, 0, -3), Vector3(57, 0, 3), Vector3(63, 0, 3)])
	nm.add_polygon(PackedInt32Array([0, 1, 3, 2]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	_world.add_child(region)
	await wait_real(_tree, func() -> bool: return _body.mover.closest_point(Vector3(60, 0, 0)).x > 56.0, 10.0)
	await _new_dog(73)
	_player(2, Vector3(28, 0, 0))
	_make_master(2)
	_body.teleport(Vector3(60, 0, 0), 0.0)
	await _run(8.0)
	check(_body.cut_off(), "chemin coupé non remarqué")
	check(await _run(50.0, func() -> bool: return dog.global_position.x < 45.0), "figé sur son îlot : %s" % dog.activity())
	var gap: float = dog.global_position.distance_to(Vector3(28, 0, 0))
	check(gap > 5.0 and gap < 24.0, "ramené à %.0f m de son maître" % gap)
	_clear_players()
