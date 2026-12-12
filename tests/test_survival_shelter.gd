extends TestCase
## Maisons sûres et barricade : critères cohérents avec le plan publié par la maison (porte
## d'entrée, trous du toit, ouvertures du rez-de-chaussée) sur plusieurs graines ; au moins une
## maison sûre près du départ dans des mondes complets ; barricade posée de l'intérieur (délai,
## objet consommé, refus porte ouverte / dehors) -> porte bloquée, joueurs et créatures ne passent
## plus ; is_protected dedans / dehors ; retrait (objet rendu) ; arrivée tardive.

const SEEDS: Array[int] = [3, 7, 11, 19, 23, 37, 41, 58, 64, 77]
const WORLD_SEEDS: Array[int] = [1, 42]
## Rayon de départ (m) dans lequel on doit trouver une maison sûre.
const START_RADIUS := 150.0
const PLAYER := preload("res://player/player.tscn")
const Ground := preload("res://tests/house_test_ground.gd")


func run(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var houses: Array[ProceduralHouse] = []
	var counts: Dictionary[StringName, int] = {}
	var safe: int = 0
	for i: int in SEEDS.size():
		var h := ProceduralHouse.new()
		h.name = "House_%d" % SEEDS[i]
		h.house_seed = SEEDS[i]
		h.position = Vector3(i * 40.0, 0.0, 0.0)
		root.add_child(h)
		houses.append(h)
		var r: ShelterReport = ShelterEvaluator.evaluate(h)
		_check_coherent(h, r)
		for id: StringName in r.passed:
			counts[id] = counts.get(id, 0) + 1
		safe += 1 if r.ok() else 0
	print("  critères remplis sur %d maisons : %s ; sûres : %d" % [SEEDS.size(), counts, safe])
	check(safe > 0, "aucune maison sûre sur %d graines" % SEEDS.size())
	for c: ShelterCriterion in SurvivalRegistry.CRITERIA:
		check(counts.get(c.id, 0) > 0, "critère %s jamais rempli" % c.id)
	# Une maison avec porte d'entrée, sûre de préférence, pour la barricade.
	var house: ProceduralHouse = null
	for h: ProceduralHouse in houses:
		var r: ShelterReport = ShelterEvaluator.evaluate(h)
		if r.has(&"porte_entree") and (house == null or r.ok()):
			house = h
	check(house != null, "aucune porte d'entrée utilisable")
	if house != null:
		await _check_barricade(tree, root, house)
	root.queue_free()
	await tree.process_frame
	for s: int in WORLD_SEEDS:
		await _check_world(tree, s)


## Critères = ce que la maison publie.
func _check_coherent(h: ProceduralHouse, r: ShelterReport) -> void:
	var info: OpeningsData.DoorInfo = FrontDoorCriterion.front_door_info(h)
	check(r.has(&"porte_entree") == (info != null), "maison %d : porte d'entrée incohérente" % h.house_seed)
	if info != null:
		check(info.opening == h.plan.front_door() and info.door != null and not info.door.fixed, "maison %d : porte d'entrée qui n'est pas celle du plan" % h.house_seed)
	var dmg: DamageData = h.ctx.data(&"damage") as DamageData
	check(r.has(&"toit_intact") == (dmg == null or dmg.sky.is_empty()), "maison %d : toit incohérent" % h.house_seed)
	var sealed: GroundSealedCriterion = null
	for c: ShelterCriterion in SurvivalRegistry.CRITERIA:
		if c is GroundSealedCriterion:
			sealed = c
	if sealed != null:
		check(r.has(&"rdc_ferme") == (sealed.open_count(h) <= sealed.max_open), "maison %d : rez-de-chaussée incohérent" % h.house_seed)
	check(r.ok() == r.reasons.is_empty() and r.score() + r.reasons.size() == r.total, "maison %d : rapport incohérent" % h.house_seed)


func _check_barricade(tree: SceneTree, root: Node3D, house: ProceduralHouse) -> void:
	Ground.make(root, house.plan)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1)
	var game: SurvivalGame = SurvivalGame.create(players)
	root.add_child(game)
	await tree.process_frame
	game.bind_world(root)
	var shelter: SurvivalShelter = game.shelter
	var f: FrontDoor = shelter.doors.get(house.house_seed)
	check(f != null and f.get_parent() == house, "maison %d : pas de FrontDoor" % house.house_seed)
	if f == null:
		return
	var r: ShelterReport = shelter.report_of(house)
	check(f.aim.prompt.contains(r.score_text()), "invite sans le score : %s" % f.aim.prompt)
	var inside: Vector3 = house.to_global(f.face * Vector3(0.0, 0.1, 0.9))
	var outside: Vector3 = house.to_global(f.face * Vector3(0.0, 0.1, -1.6))
	check(shelter.house_at(inside) == house and shelter.house_at(outside) == null, "dedans / dehors mal reconnus")
	check(ShelterQuery.contains(house, inside) and not ShelterQuery.contains(house, inside + Vector3.UP * 30.0), "contains : hauteur ignorée")
	# Visée « Barricader » seulement avec des planches en main.
	var inv: Inventory = game.items.inventory_of(1)
	check(not f.aim.enabled, "visée active sans planches")
	inv.add(ItemStack.new(&"planches", 2))
	game.items.inventory_changed(1)
	check(f.aim.enabled, "visée inactive avec des planches en main")
	# Refus : dehors, porte ouverte.
	p1.global_position = outside
	game.sync._handle_request(1, &"barricade", [house.house_seed])
	check(shelter.jobs.is_empty(), "barricade acceptée depuis dehors")
	p1.global_position = inside
	f.door.snap(f.door.open_angle)
	game.sync._handle_request(1, &"barricade", [house.house_seed])
	check(shelter.jobs.is_empty(), "barricade acceptée porte ouverte")
	f.door.snap(0.0)
	# Pose : délai, puis planches consommées, barricade chez tous.
	game.sync._handle_request(1, &"barricade", [house.house_seed])
	check(shelter.jobs.has(1), "barricade refusée de l'intérieur, porte fermée")
	p1.global_position = inside
	shelter.tick(game.tuning.barricade_seconds * 0.5)
	check(not shelter.is_barricaded(house.house_seed), "barricade posée avant le délai")
	p1.global_position = inside
	shelter.tick(game.tuning.barricade_seconds)
	check(shelter.is_barricaded(house.house_seed) and inv.count_of(&"planches") == 1, "barricade non posée ou planches non consommées (%d)" % inv.count_of(&"planches"))
	check(f.get_node_or_null(^"Barricade") != null and not f.aim.enabled, "planches absentes de la porte")
	var want: ShelterQuery.Level = ShelterQuery.Level.ABRI if r.ok() else ShelterQuery.Level.SOUS_TOIT
	p1.global_position = inside
	check(shelter.is_protected(p1) == want, "dedans : %s au lieu de %s" % [ShelterQuery.LEVEL_NAMES[shelter.is_protected(p1)], ShelterQuery.LEVEL_NAMES[want]])
	p1.global_position = outside
	check(shelter.is_protected(p1) == ShelterQuery.Level.DEHORS, "dehors : pas DEHORS")
	p1.global_position = inside + Vector3(0.0, 40.0, 0.0)
	await physics_frames(tree, 2)
	# Porte bloquée : le battant ne s'ouvre plus vers l'intérieur ; personne ne traverse.
	f.door.net_set_open(true)
	await physics_frames(tree, 120)
	check(not _crosses_inward(f.door, f), "le battant s'ouvre à travers la barricade")
	for creature: bool in [true, false]:
		var crossed: bool = await _walk_through(tree, root, house, f, creature)
		check(not crossed, "%s a traversé la porte barricadée" % ("une créature" if creature else "un joueur"))
	# Arrivée tardive : l'état complet repose la barricade.
	shelter.set_barricade(house.house_seed, &"")
	game.sync._apply_public(&"shelter_state", [{house.house_seed: &"planches"}])
	check(shelter.is_barricaded(house.house_seed) and f.get_node_or_null(^"Barricade") != null, "état d'arrivée tardive non appliqué")
	# Retrait de l'intérieur : objet rendu.
	p1.global_position = inside
	game.sync._handle_request(1, &"unbarricade", [house.house_seed])
	p1.global_position = inside
	shelter.tick(game.tuning.unbarricade_seconds + 0.1)
	check(not shelter.is_barricaded(house.house_seed) and inv.count_of(&"planches") == 2, "retrait : barricade restée ou objet non rendu")
	check(f.get_node_or_null(^"Barricade") == null, "planches restées après le retrait")
	# Témoin : sans barricade, porte ouverte, une créature passe.
	f.door.snap(f.door.open_angle)
	await physics_frames(tree, 2)
	check(await _walk_through(tree, root, house, f, true), "témoin : la créature ne passe pas la porte ouverte sans barricade")
	game.queue_free()
	players.queue_free()


## Un corps (créature ou joueur) marche de dehors vers dedans : a-t-il franchi la porte ?
func _walk_through(tree: SceneTree, root: Node3D, house: ProceduralHouse, f: FrontDoor, creature: bool) -> bool:
	var body := CharacterBody3D.new()
	if not creature:
		body.add_to_group(&"player")
	body.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.6
	cs.shape = cap
	cs.position.y = 0.9
	body.add_child(cs)
	root.add_child(body)
	body.global_position = house.to_global(f.face * Vector3(0.0, 0.05, -1.2))
	var dir: Vector3 = (house.global_transform.basis * f.face.basis.z).normalized()
	await physics_frames(tree, 2)
	for i: int in 240:
		body.velocity = dir * 2.0
		body.move_and_slide()
		await tree.physics_frame
	var depth: float = (f.face.affine_inverse() * house.to_local(body.global_position)).z
	body.queue_free()
	return depth > 0.3


## Le battant dépasse-t-il nettement la face intérieure (ouvert vers l'intérieur) ?
func _crosses_inward(door: HouseDoor, f: FrontDoor) -> bool:
	var tip: Vector3 = door.global_transform * Vector3(door.hand * door.size.x, 1.0, 0.0)
	var house: Node3D = f.get_parent() as Node3D
	return (f.face.affine_inverse() * house.to_local(tip)).z > FrontDoor.GAP + 0.05


func _check_world(tree: SceneTree, s: int) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var ctx: GenContext = await GenPipeline.run(s, root)
	var o: Vector3 = ctx.spawn.origin
	var near: int = 0
	var safe: int = 0
	var best: float = INF
	for n: Node in root.find_children("House_*", "", true, false):
		var h: ProceduralHouse = n as ProceduralHouse
		if h == null:
			continue
		var d: float = Vector2(h.global_position.x - o.x, h.global_position.z - o.z).length()
		if d > START_RADIUS:
			continue
		near += 1
		if ShelterEvaluator.evaluate(h).ok():
			safe += 1
			best = minf(best, d)
	print("  graine %d : %d maisons à moins de %.0f m du départ, %d sûres (la plus proche à %.0f m)" % [s, near, START_RADIUS, safe, best])
	check(safe > 0, "graine %d : aucune maison sûre à moins de %.0f m du départ" % [s, START_RADIUS])
	root.queue_free()
	await tree.process_frame


func _player(parent: Node, id: int) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	parent.add_child(p)
	return p

