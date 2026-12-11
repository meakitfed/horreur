extends TestCase
## Créature dans la scène principale : présente après génération, sur le navmesh, loin du joueur.
## Capture (player_caught) : la vue passe à la créature puis revient au joueur (comportement par
## défaut du module). G pendant une capture : vue et contrôle rendus, nouvelle créature.


func run(tree: SceneTree) -> void:
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	var world: World = main.get_node("World")
	var player: CharacterBody3D = main.get("local_player")
	var camera: Camera3D = player.get_node("Head/Camera3D")
	var t0: int = Time.get_ticks_msec()
	await _wait_world(tree, world)
	var sum: float = 0.0
	for k: String in world.ctx.timings:
		sum += float(world.ctx.timings[k])
	print("génération en jeu (étalée sur plusieurs images) : %d ms, dont navigation %.0f ms (somme des étapes %.0f ms)" % [
			Time.get_ticks_msec() - t0, world.ctx.timings["navigation"], sum])
	check(not world.ctx.monsters.is_empty(), "pas de monstre dans le monde")
	if world.ctx.monsters.is_empty():
		main.queue_free()
		return
	var monster: Monster = world.ctx.monsters[0]
	check(monster.is_inside_tree() and monster.scene_file_path == MonsterRegistry.DEFS[0].scene.resource_path,
			"premier monstre inattendu : %s" % monster.scene_file_path)
	var flat: float = Vector2(monster.global_position.x - player.global_position.x, monster.global_position.z - player.global_position.z).length()
	var min_d: float = MonsterRegistry.DEFS[0].min_player_distance
	check(flat >= min_d - 0.5, "créature à %.1f m du joueur (minimum de sa def : %.0f m)" % [flat, min_d])
	# Mise à jour de la carte en tâche de fond : temps réel.
	var ready: bool = await wait_real(tree, func() -> bool: return monster.nav_ready(), 20.0)
	check(ready, "la créature ne trouve pas le navmesh")

	# Lampe du vrai joueur : elle vacille quand la créature est proche (sens coupés pour l'occasion).
	var flashlight: SpotLight3D = player.get_node("Flashlight")
	check(monster.lamp_fx.flashlight == flashlight, "la créature n'a pas trouvé la lampe du joueur")
	monster.perception.enabled = false
	var fwd: Vector3 = -player.global_transform.basis.z
	monster.global_position = player.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * 3.0
	var base_energy: float = flashlight.light_energy
	var min_energy: float = base_energy
	for i: int in 120:
		await tree.physics_frame
		await tree.process_frame
		min_energy = minf(min_energy, flashlight.light_energy)
	check(monster.get_presence() > 0.0, "présence nulle à 3 m du joueur")
	check(min_energy < base_energy * 0.95, "la lampe ne vacille pas (énergie min %.2f / %.2f)" % [min_energy, base_energy])
	monster.perception.enabled = true

	# Capture : la séquence d'attaque est lancée à 1,5 m du joueur.
	var caught: Array[int] = [0]
	monster.player_caught.connect(func(_p: Node3D) -> void: caught[0] += 1)
	await _start_attack(tree, monster, player)
	var got: bool = await _wait_until(tree, func() -> bool: return caught[0] > 0, 4.0)
	check(got, "player_caught non émis")
	check(main.get_viewport().get_camera_3d() != camera, "la vue n'est pas passée à la créature")
	check(not player.is_physics_processing(), "joueur non figé pendant la capture")
	var back: bool = await _wait_until(tree, func() -> bool: return main.get_viewport().get_camera_3d() == camera, 6.0)
	check(back, "la vue ne revient pas au joueur après la capture")
	check(player.is_physics_processing(), "joueur toujours figé après la capture")
	check(monster.state == Monster.RECOVER, "créature en %s après la capture (RECOVER attendu)" % monster.get_state_name())

	# G pendant une capture.
	await _start_attack(tree, monster, player)
	await physics_frames(tree, 60)
	check(monster.attack.active, "seconde capture non lancée")
	var ev := InputEventAction.new()
	ev.action = &"regenerate_world"
	ev.pressed = true
	main.call(&"_unhandled_input", ev)
	await tree.process_frame
	await _wait_world(tree, world)
	await physics_frames(tree, 10)
	check(main.get_viewport().get_camera_3d() == camera, "G pendant une capture : vue non rendue au joueur")
	check(player.is_physics_processing(), "G pendant une capture : joueur toujours figé")
	check(not is_instance_valid(monster), "ancienne créature toujours là après G")
	check(not world.ctx.monsters.is_empty() and world.ctx.monsters[0].is_inside_tree(), "pas de nouvelle créature après G")
	print("créature à %.0f m du joueur ; lampe qui vacille (min %.2f / %.2f) ; capture : vue rendue au joueur ; G pendant une capture : OK" % [flat, min_energy, base_energy])
	main.queue_free()
	await tree.process_frame


func _start_attack(tree: SceneTree, monster: Monster, player: CharacterBody3D) -> void:
	var fwd: Vector3 = -player.global_transform.basis.z
	monster.global_position = player.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * 1.5
	monster.velocity = Vector3.ZERO
	await physics_frames(tree, 2)
	monster.locomotion.snap_feet()
	monster.change_state(Monster.ATTACK)


func _wait_world(tree: SceneTree, world: World) -> void:
	var main: Node = world.get_parent()
	while world.busy or world.ctx == null or bool(main.call(&"in_van")):  # Intro : camionnette.
		await tree.process_frame
	await tree.process_frame


func _wait_until(tree: SceneTree, condition: Callable, timeout: float) -> bool:
	for i: int in int(timeout * 120.0):
		if condition.call():
			return true
		await tree.physics_frame
	return condition.call()
