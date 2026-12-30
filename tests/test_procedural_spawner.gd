extends TestCase
## Apparitions de monstres procéduraux dans la partie (PMSpawner) : toutes les 30 s après la
## camionnette, à ~40 m d'un joueur, au sol, graines différentes ; construction identique depuis
## une même graine (hôte / client) ; limite de monstres respectée ; plusieurs minutes sans erreur.


func run(tree: SceneTree) -> void:
	_test_same_build()
	# Coupés en jeu (SurvivalTuning.proc_monsters_enabled) : réactivés ici pour les tester.
	var tuning: SurvivalTuning = SurvivalRegistry.tuning()
	var before: bool = tuning.proc_monsters_enabled
	tuning.proc_monsters_enabled = true
	await _test_spawns(tree)
	tuning.proc_monsters_enabled = before


func _test_spawns(tree: SceneTree) -> void:
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	var world: World = main.get_node("World")
	var player: CharacterBody3D = main.get("local_player")
	while world.busy or world.ctx == null or bool(main.call(&"in_van")):
		await tree.process_frame
	var spawner: PMSpawner = main.get_node_or_null("ProcMonsters") as PMSpawner
	check(spawner != null and spawner.active, "pas de PMSpawner actif après la camionnette")
	if spawner == null:
		main.queue_free()
		return
	await wait_real(tree, func() -> bool:
		var map: RID = main.get_world_3d().navigation_map
		return NavigationServer3D.map_get_iteration_id(map) > 0, 20.0)

	# Apparitions à l'intervalle (temps simulé : --fixed-fps 120).
	var times: Array[float] = []
	var seeds: Array[int] = []
	var t: Array[float] = [0.0]
	spawner.spawned.connect(func(m: ProcMonster) -> void:
		times.append(t[0])
		seeds.append(m.genome.seed_id)
		_check_spawn(m, player, world.ctx))
	var frames: int = int((PMSpawner.SPAWN_INTERVAL * 2.0 + 3.0) * 120.0)
	for i: int in frames:
		await tree.process_frame
		t[0] += 1.0 / 120.0
	check(times.size() == 2, "%d apparition(s) en %.0f s (2 attendues)" % [times.size(), t[0]])
	if times.size() == 2:
		# Tolérance 2 s : le signal part une fois le corps soudé construit sur un fil de travail
		# (0,3 à 1,3 s selon la graine, mesuré le 14/12/2026) ; l'écart des demandes reste 30 s.
		check(absf(times[1] - times[0] - PMSpawner.SPAWN_INTERVAL) < 2.0, "écart entre apparitions : %.1f s" % (times[1] - times[0]))

	# Limite : on force beaucoup d'apparitions, le joueur bouge un peu, les monstres vivent.
	for k: int in 14:
		spawner.spawn_random()
		for i: int in 120:
			await tree.process_frame
			t[0] += 1.0 / 120.0
		check(spawner.alive_count() <= PMSpawner.MAX_ALIVE, "limite dépassée : %d monstres" % spawner.alive_count())
	# Quelques minutes simulées en tout.
	for i: int in 120 * 60:
		await tree.process_frame
		t[0] += 1.0 / 120.0
	check(spawner.monsters.size() <= PMSpawner.MAX_ALIVE, "limite dépassée à la fin : %d" % spawner.monsters.size())
	check(spawner.monsters.size() >= 4, "trop peu de monstres vivants : %d" % spawner.monsters.size())
	var unique: Dictionary = {}
	for s: int in seeds:
		unique[s] = true
	check(unique.size() == seeds.size() and seeds.size() >= 8, "graines répétées ou trop peu d'apparitions : %d / %d" % [unique.size(), seeds.size()])
	for m: ProcMonster in spawner.monsters.values():
		var h: float = spawner.pm_world.ground_at(m.global_position)
		check(absf(m.global_position.y - h) < 0.5, "%s pas au sol (%.2f / %.2f)" % [m.name, m.global_position.y, h])
	print("apparitions : %d en %.0f s simulées ; vivants %d (max %d) ; assemblage fil principal : dernier %.1f ms, pire %.1f ms" % [
			seeds.size(), t[0], spawner.monsters.size(), PMSpawner.MAX_ALIVE, spawner.last_main_ms, spawner.worst_main_ms])
	main.queue_free()
	await tree.process_frame


func _check_spawn(m: ProcMonster, player: Node3D, ctx: GenContext) -> void:
	var flat: float = Vector2(m.global_position.x - player.global_position.x, m.global_position.z - player.global_position.z).length()
	var d: float = PMSpawner.SPAWN_DISTANCE
	check(flat > d * 0.75 and flat < d * 1.25 + 3.0, "monstre à %.1f m du joueur (~%.0f attendu)" % [flat, d])
	var h: float = ctx.height.sample(Vector2(m.global_position.x, m.global_position.z))
	check(absf(m.global_position.y - h) < 0.7, "apparition hors sol : y %.2f, terrain %.2f" % [m.global_position.y, h])
	check(h > ctx.water_level + 0.25, "apparition dans l'eau")


## Hôte et client construisent le même monstre depuis la même graine.
func _test_same_build() -> void:
	for s: int in [12345, 987654321, 42]:
		var a: Dictionary = ProcMonster.prebuild(PMGenome.from_seed(s))
		var b: Dictionary = ProcMonster.prebuild(PMGenome.from_seed(s))
		var ma: ArrayMesh = a[&"mesh"]
		var mb: ArrayMesh = b[&"mesh"]
		var va: PackedVector3Array = ma.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var vb: PackedVector3Array = mb.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		check(va == vb, "graine %d : maillages différents" % s)
		check((a[&"phen"] as PMPhenotype).genome.fingerprint() == (b[&"phen"] as PMPhenotype).genome.fingerprint(), "graine %d : génomes différents" % s)
