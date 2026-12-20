extends TestCase
## Raccourci de debug F6 (CellarTour) : chaque cave du monde a un point d'accès où le joueur tient
## au sol (ni chute, ni mur), caves reliées à la mine d'abord, en boucle. Et WorldCache : la graine
## solo est réutilisée tant que l'empreinte de génération ne change pas.


func run(tree: SceneTree) -> void:
	_test_world_cache()
	var main: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	var world: World = main.get_node("World")
	var player: CharacterBody3D = main.get("local_player")
	while world.busy or world.ctx == null or bool(main.call(&"in_van")):
		await tree.process_frame
	await physics_frames(tree, 10)
	var tour: CellarTour = main.get_node("CellarTour")
	var spots: Array[CellarSpot] = CellarTour.ordered(world.ctx)
	var mines: int = 0
	for s: CellarSpot in spots:
		mines += 1 if s.mine else 0
	print("graine %d : %d caves dont %d reliées à la mine" % [world.ctx.world_seed, spots.size(), mines])
	check(not spots.is_empty(), "aucune cave dans le monde de test")
	check(mines > 0, "aucune cave reliée à la mine dans le monde de test")
	for i: int in spots.size():
		var s: CellarSpot = spots[i]
		var msg: String = tour.next(world.ctx, player)
		print(msg)
		check(msg.begins_with("Cave %d/%d" % [i + 1, spots.size()]), "message inattendu : " + msg)
		if i < mines:
			check(s.mine and msg.contains("mine"), "cave %d : caves reliées pas en premier" % (i + 1))
		# Pas de mouvement voulu : le joueur doit rester sur place, au sol.
		await physics_frames(tree, 60)
		var p: Vector3 = player.global_position
		var dh: float = Vector2(p.x - s.position.x, p.z - s.position.z).length()
		check(player.is_on_floor(), "cave %d (maison %d) : joueur pas au sol (%s)" % [i + 1, s.house_seed, p])
		check(absf(p.y - s.position.y) < 0.3 and dh < 0.4, "cave %d (maison %d) : joueur déplacé de %.2f m (h) / %.2f m (v)" % [i + 1, s.house_seed, dh, p.y - s.position.y])
	var again: String = tour.next(world.ctx, player)
	check(again.begins_with("Cave 1/"), "pas de retour à la première cave : " + again)
	main.queue_free()
	await tree.process_frame


func _test_world_cache() -> void:
	# Sauvegarde du vrai cache de l'utilisateur, restauré à la fin.
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(WorldCache.FILE) if FileAccess.file_exists(WorldCache.FILE) else PackedByteArray()
	WorldCache.clear()
	check(WorldCache.solo_seed(77) == 77, "sans cache : la graine tirée n'est pas utilisée")
	WorldCache.remember(1234)
	check(WorldCache.solo_seed(77) == 1234, "cache : graine précédente non réutilisée")
	var cfg := ConfigFile.new()
	cfg.load(WorldCache.FILE)
	cfg.set_value("world", "gen_hash", "ancienne")
	cfg.save(WorldCache.FILE)
	check(WorldCache.solo_seed(77) == 77, "empreinte changée : ancien monde réutilisé")
	check(not FileAccess.file_exists(WorldCache.FILE), "empreinte changée : cache non supprimé")
	check(WorldCache.gen_hash() == WorldCache.gen_hash() and WorldCache.gen_hash().length() == 64, "empreinte instable")
	if not backup.is_empty():
		var f := FileAccess.open(WorldCache.FILE, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
