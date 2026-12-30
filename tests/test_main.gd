extends TestCase
## Scène principale : le monde se génère (étalé sur plusieurs images), le joueur apparaît
## et tient sur le sol ; la régénération (touche G) change de graine et replace le joueur.


func run(tree: SceneTree) -> void:
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	var world: World = main.get_node("World")
	var player: CharacterBody3D = main.get("local_player")
	var label: Label = main.get_node("HUD/SeedLabel")
	var frames: int = await _wait_world(tree, world)
	print("génération initiale étalée sur %d images" % frames)
	await _check_player(tree, world, player, "graine initiale")
	check(label.text.begins_with("graine %d" % world.ctx.world_seed), "label inattendu : " + label.text)

	# Chien : présent après la descente, remplacé par un autre avec le monde.
	var dogs: CompanionGame = main.get_node("Companions")
	check(await wait_real(tree, func() -> bool: return dogs.first() != null, 20.0), "pas de chien dans la partie")
	var dog: Companion = dogs.first()

	# Touche G simulée.
	var old_seed: int = world.ctx.world_seed
	var ev := InputEventAction.new()
	ev.action = &"regenerate_world"
	ev.pressed = true
	main.call(&"_unhandled_input", ev)
	await tree.process_frame
	check(world.busy, "G n'a pas lancé de régénération")
	await tree.process_frame
	check(dogs.first() == null and not is_instance_valid(dog), "ancien chien gardé après G")
	await _wait_world(tree, world)
	check(world.ctx.world_seed != old_seed, "même graine après G")
	await _check_player(tree, world, player, "après G")
	check(label.text.contains(str(world.ctx.world_seed)) and label.text.contains("G :"), "label inattendu : " + label.text)
	check(await wait_real(tree, func() -> bool: return dogs.first() != null, 20.0) and dogs.companions.size() == 1, "pas un chien et un seul après G")
	main.queue_free()
	await tree.process_frame


func _wait_world(tree: SceneTree, world: World) -> int:
	var frames: int = 0
	var main: Node = world.get_parent()
	while world.busy or world.ctx == null or bool(main.call(&"in_van")):  # Intro : camionnette.
		await tree.process_frame
		frames += 1
	await tree.process_frame
	return frames


func _check_player(tree: SceneTree, world: World, player: CharacterBody3D, what: String) -> void:
	var spawn: Vector3 = world.ctx.spawn.origin
	await physics_frames(tree, 90)
	check(player.is_on_floor(), "%s : joueur pas au sol" % what)
	check(player.global_position.distance_to(spawn) < 0.5, "%s : joueur à %.2f m du point d'apparition" % [what, player.global_position.distance_to(spawn)])
	var surface: StringName = player.call(&"_ground_surface")
	print("%s : graine %d, joueur %s, surface « %s »" % [what, world.ctx.world_seed, player.global_position, surface])
