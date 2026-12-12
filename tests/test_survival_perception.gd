extends TestCase
## Rendu des effets de survie : shader plein écran compilé et masqué au repos, paramètres appliqués
## au joueur local seulement, ouïe (passe-bas Master, sifflement), vitesse et course modulées
## (vrai player.tscn sur un sol), endurance consommée en course, demandes / diffusions de SurvivalSync.

const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	var shader: Shader = load("res://survival/perception/perception.gdshader")
	check(shader != null and not shader.get_shader_uniform_list().is_empty(), "perception.gdshader non compilable")
	var master: int = AudioServer.get_bus_index(&"Master")
	var master_effects: int = AudioServer.get_bus_effect_count(master)

	var tuning: SurvivalTuning = SurvivalRegistry.tuning().duplicate()
	tuning.max_stamina = 3.0  # Course courte : épuisement rapide.
	var root := Node3D.new()
	tree.root.add_child(root)
	_floor(root)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var local: CharacterBody3D = _player(players, 1, Vector3(0.0, 0.05, 0.0))
	var remote: CharacterBody3D = _player(players, 2, Vector3(8.0, 0.05, 0.0))
	var game: SurvivalGame = SurvivalGame.create(players, tuning)
	root.add_child(game)
	await physics_frames(tree, 10)
	var s1: SurvivorStats = game.stats_of_peer(1)
	var s2: SurvivorStats = game.stats_of_peer(2)
	check(s1 != null and s2 != null, "SurvivorStats absent sous Players/<id>")
	check(game.local_stats() == s1, "stats locales mal branchées")
	check(not game.perception_fx.rect.visible, "shader visible sans effet (coût inutile)")
	check(not game.audio_fx.is_muffle_enabled(), "passe-bas actif sans effet")
	if s1 == null or s2 == null:
		root.queue_free()
		return

	# Effets sur le joueur distant : rien ne change chez le joueur local.
	game.apply_effect(2, &"ivresse")
	game.apply_effect(2, &"acouphene")
	await physics_frames(tree, 120 * 5)
	check(s2.profile.get_value(Stat.VISION_WOBBLE) > 0.2, "profil du joueur 2 non résolu")
	check(not game.perception_fx.rect.visible and is_equal_approx(float(local.get(&"move_mul")), 1.0), "effet du joueur 2 appliqué au joueur local")
	check(game.audio_fx.ring <= 0.0, "acouphène du joueur 2 entendu par le joueur local")

	var walk: float = await _speed(tree, local, false)
	check(absf(walk - float(local.get(&"walk_speed"))) < 0.15, "vitesse de marche %.2f" % walk)

	# Effets sur le joueur local.
	game.apply_effect(1, &"ivresse")
	game.apply_effect(1, &"acouphene")
	await physics_frames(tree, 120 * 5)
	var mat: ShaderMaterial = game.perception_fx.material
	check(game.perception_fx.rect.visible, "shader masqué malgré l'ivresse")
	check(float(mat.get_shader_parameter(&"wobble")) > 0.2 and float(mat.get_shader_parameter(&"double_vision")) > 0.1, "paramètres du shader non appliqués")
	check(game.audio_fx.is_muffle_enabled() and game.audio_fx.lowpass.cutoff_hz < 5000.0, "ouïe non étouffée")
	check(game.audio_fx.ring > 0.5 and game.audio_fx.ring_player.playing, "pas de sifflement")
	var drunk: float = await _speed(tree, local, false)
	check(absf(drunk - walk * 0.9) < 0.15, "vitesse ivre %.2f (%.2f attendu)" % [drunk, walk * 0.9])

	# Course : l'endurance baisse, épuisé -> plus de course, puis récupération.
	game.sync.request(&"_inconnue")  # Demande sans gestionnaire : ignorée sans planter.
	s1.remove_effect(&"ivresse", true)
	await physics_frames(tree, 10)
	check(is_equal_approx(float(local.get(&"move_mul")), 1.0), "move_mul non rétabli")
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	var max_speed: float = 0.0
	for i: int in 120 * 2:
		await tree.physics_frame
		max_speed = maxf(max_speed, Vector2(local.velocity.x, local.velocity.z).length())
	check(max_speed > float(local.get(&"walk_speed")) + 0.5, "pas de course (%.2f)" % max_speed)
	check(s1.is_exhausted() and not bool(local.get(&"can_sprint")), "endurance non consommée (%.2f)" % s1.stamina)
	var tired: float = Vector2(local.velocity.x, local.velocity.z).length()
	check(tired < float(local.get(&"walk_speed")) + 0.2, "court encore épuisé (%.2f)" % tired)
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await physics_frames(tree, 120 * 3)
	check(not s1.is_exhausted() and bool(local.get(&"can_sprint")), "endurance non récupérée (%.2f)" % s1.stamina)

	# Synchro : squelette demandes / diffusions, profil reçu chez un propriétaire client.
	var got: Array = []
	game.sync.on_request(&"test", func(peer: int, args: Array) -> void: got.append([peer, args]))
	game.sync.on_public(&"etat", func(args: Array) -> void: got.append(args))
	game.sync.request(&"test", [42])
	game.sync.broadcast(&"etat", [7])
	check(got.size() == 2 and got[0] == [1, [42]] and got[1] == [7], "demande / diffusion : %s" % [got])
	var p := PerceptionProfile.new()
	p.values[Stat.VISION_DARK] = 0.7
	s2.apply_remote(p.to_packed(), PackedFloat32Array([50.0, 40.0, 30.0, 20.0, 100.0]))
	check(is_equal_approx(s2.profile.get_value(Stat.VISION_DARK), 0.7) and is_equal_approx(s2.health, 50.0), "profil / valeurs vitales reçus non appliqués")

	root.queue_free()
	await tree.process_frame
	await tree.process_frame
	check(AudioServer.get_bus_effect_count(master) == master_effects, "effets du bus Master non retirés")


func _floor(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	col.shape = box
	body.add_child(col)
	body.position = Vector3(0.0, -0.5, 0.0)
	parent.add_child(body)


func _player(parent: Node, id: int, pos: Vector3) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	p.position = pos
	parent.add_child(p)
	return p


## Vitesse horizontale stabilisée en avançant (course ou marche).
func _speed(tree: SceneTree, player: CharacterBody3D, sprint: bool) -> float:
	Input.action_press(&"move_forward")
	if sprint:
		Input.action_press(&"sprint")
	await physics_frames(tree, 90)
	var v: float = Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await physics_frames(tree, 60)
	return v
