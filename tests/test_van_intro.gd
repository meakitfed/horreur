extends TestCase
## Camionnette du début de partie (intro/van) : se construit vite, fermée, sons générés, bus radio ;
## dans main.tscn, le joueur y attend pendant la génération puis passe au point d'apparition.


func run(tree: SceneTree) -> void:
	var was: bool = VanIntro.mission_enabled
	VanIntro.mission_enabled = true  # Ici on teste le vrai déroulé, message radio compris.
	_check_build(tree)
	await _check_main(tree)
	VanIntro.mission_enabled = was


func _check_build(tree: SceneTree) -> void:
	var t0: int = Time.get_ticks_usec()
	var van := VanIntro.new()
	tree.root.add_child(van)
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("camionnette construite en %.1f ms" % ms)
	check(ms < 150.0, "camionnette trop lente à construire : %.1f ms" % ms)
	check(van.global_position == VanIntro.ORIGIN, "camionnette hors de sa place")
	var shell: StaticBody3D = van.get_node_or_null("Interior/Shell") as StaticBody3D
	check(shell != null and shell.get_child_count() >= 6, "caisse sans collisions (plancher, murs, toit)")
	check(shell != null and shell.get_meta(&"surface", &"") == &"wood", "plancher sans surface de pas")
	check(van.interior.lamp != null and van.interior.radio != null, "plafonnier ou radio absents")
	var box: AABB = van.interior.inner_box()
	for i: int in 4:
		check(box.has_point(van.interior.spot(i) + Vector3.UP * 0.5), "place %d hors de la caisse" % i)
	var engine: AudioStreamWAV = VanSounds.engine()
	var noise: AudioStreamWAV = VanSounds.radio_static()
	check(engine.loop_mode == AudioStreamWAV.LOOP_FORWARD and engine.get_length() > 1.0, "boucle moteur invalide")
	check(noise.loop_mode == AudioStreamWAV.LOOP_FORWARD and noise.data.size() > 1000, "grésillement invalide")
	check(AudioServer.get_bus_index(&"Radio") >= 0, "bus audio Radio absent")
	check((van.get_node("Interior/Radio/Static") as AudioStreamPlayer3D).bus == &"Radio", "grésillement hors du bus Radio")
	check(van.radio_done == (VanIntro.mission_stream() == null), "état du message radio incohérent")
	van.free()


func _check_main(tree: SceneTree) -> void:
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	var world: World = main.get_node("World")
	var player: CharacterBody3D = main.get("local_player")
	var van: VanIntro = main.get_node_or_null("VanIntro") as VanIntro
	check(van != null and bool(main.call(&"in_van")), "pas de camionnette au début de la partie")
	if van == null:
		main.queue_free()
		return
	var inside: AABB = van.interior.inner_box()
	inside.position += VanIntro.ORIGIN
	await physics_frames(tree, 30)
	check(world.busy, "la génération ne tourne pas pendant l'intro")
	check(inside.grow(0.1).has_point(player.global_position + Vector3.UP * 0.5), "joueur hors de la camionnette : %s" % player.global_position)
	check(player.process_mode != Node.PROCESS_MODE_DISABLED, "joueur figé dans la camionnette (il doit pouvoir regarder)")
	var survival: SurvivalGame = main.get_node("Survival")
	check(survival.cycle.watch_van and not survival.cycle.running, "le cycle jour/nuit tourne déjà dans la camionnette")
	var t0: int = Time.get_ticks_msec()
	var left: bool = await wait_real(tree, func() -> bool: return not bool(main.call(&"in_van")), 240.0)
	check(left, "la camionnette ne s'arrête jamais")
	check(world.ctx != null and not world.busy, "camionnette quittée avant la fin de la génération")
	print("descente de la camionnette %d ms après le début de l'attente" % (Time.get_ticks_msec() - t0))
	if left and world.ctx != null:
		await physics_frames(tree, 60)
		var d: float = player.global_position.distance_to(world.ctx.spawn.origin)
		check(d < 0.6, "joueur à %.2f m du point d'apparition" % d)
		check(not is_instance_valid(van), "camionnette non libérée")
		check(survival.cycle.running and survival.cycle.day == 1 and survival.cycle.phase == DayCycle.Phase.NUIT, "le cycle ne démarre pas de nuit à la sortie de la camionnette")
		var cam: Camera3D = player.get_node("Head/Camera3D")
		check(cam.v_offset == 0.0 and cam.rotation.z == 0.0, "secousses de la caméra non remises à zéro")
	main.queue_free()
	await tree.process_frame
