extends TestCase
## Butin des maisons : emplacements publiés par la feature loot_spots (jamais dans l'escalier ni
## devant une porte, ni dans un trou), contenu déterministe (même graine -> mêmes emplacements,
## objets, quantités, ids « graine:index »), objets posés au chargement du détail, butin pris
## absent après re-streaming, ramassage concurrent d'un butin (un seul gagnant).

const SEEDS: Array[int] = [11, 23, 37]
const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var houses: Array[ProceduralHouse] = []
	var total: int = 0
	var kitchen_loot: int = 0
	for s: int in SEEDS:
		var h: ProceduralHouse = await _house(tree, root, s, Vector3(houses.size() * 40.0, 0.0, 0.0))
		houses.append(h)
		_check_spots(h)
		var loot: Dictionary[String, ItemStack] = LootPlacer.loot_of(h)
		total += loot.size()
		for spot: LootSpot in LootPlacer.spots_of(h):
			if spot.room_type == HousePlan.RoomType.KITCHEN and LootPlacer.loot_at(h, spot) != null:
				kitchen_loot += 1
	print("  butin : %d objets dans %d maisons (%d en cuisine)" % [total, SEEDS.size(), kitchen_loot])
	check(total > 0, "aucun butin dans %d maisons" % SEEDS.size())
	check(kitchen_loot > 0, "aucun butin de cuisine")

	# Déterminisme : la même graine redonne les mêmes emplacements et le même butin.
	var twin: ProceduralHouse = await _house(tree, root, SEEDS[0], Vector3(0.0, 0.0, 60.0))
	check(_signature(twin) == _signature(houses[0]), "butin différent pour la même graine")
	twin.queue_free()

	# Pose au chargement du détail ; pris = absent, même après déchargement et rechargement.
	var placer := LootPlacer.new()
	root.add_child(placer)
	var h: ProceduralHouse = houses[0]
	for hh: ProceduralHouse in houses:
		if LootPlacer.loot_of(hh).size() >= 2:
			h = hh
			break
	placer.add_house(h)
	var keys: Array[String] = LootPlacer.loot_of(h).keys()
	check(_pickups(h) == keys.size(), "%d objets posés pour %d butins" % [_pickups(h), keys.size()])
	if keys.is_empty():
		root.queue_free()
		return
	var key: String = keys[0]
	check(placer.pickup_node(key) != null and placer.available(key).size() == 2, "butin %s introuvable" % key)
	placer.mark_taken(key)
	check(placer.available(key).is_empty(), "butin pris encore disponible")
	h.unload_detail()
	check(h.get_node_or_null(^"Loot") == null, "objets gardés sans le détail")
	await h.load_detail()
	check(h.detail_loaded and _pickups(h) == keys.size() - 1, "re-streaming : %d objets (%d attendus)" % [_pickups(h), keys.size() - 1])
	await tree.process_frame
	check(placer.pickup_node(key) == null, "butin pris reposé au rechargement")
	placer.clear()
	check(h.get_node_or_null(^"Loot") == null and placer.taken.is_empty(), "clear() incomplet")

	await _check_concurrent(tree, root, h)
	root.queue_free()
	await tree.process_frame


## Emplacements valides : indices suivis, hors escalier, hors dégagement des portes et trous.
func _check_spots(h: ProceduralHouse) -> void:
	var spots: Array[LootSpot] = LootPlacer.spots_of(h)
	check(not spots.is_empty(), "maison %d : aucun emplacement" % h.house_seed)
	var res: HouseReservations = h.ctx.reservations
	for i: int in spots.size():
		var s: LootSpot = spots[i]
		check(s.index == i, "maison %d : index %d en position %d" % [h.house_seed, s.index, i])
		check(s.room_type != HousePlan.RoomType.STAIRS, "maison %d : butin dans l'escalier" % h.house_seed)
		var fp: FloorPlan = h.ctx.level(s.level)
		var room: HousePlan.Room = fp.rooms[s.room]
		check(room.rect.has_point(Vector2(s.position.x, s.position.z)), "maison %d : emplacement %d hors de sa pièce" % [h.house_seed, i])
		var b: AABB = s.box()
		b.position.y += 0.02
		var bad: Array[HouseReservations.Entry] = res.query(s.level, b, [&"door_clearance", &"stairs", &"hole"])
		check(bad.is_empty(), "maison %d : emplacement %d sur %s" % [h.house_seed, i, bad[0].kind if not bad.is_empty() else &""])
		if fp.stair_room >= 0:
			check(not h.ctx.plan.cage.intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)), "maison %d : emplacement %d dans la cage" % [h.house_seed, i])
		if s.surface == LootSpot.FLOOR:
			check(absf(s.position.y - fp.floor_y) < 0.001, "maison %d : emplacement %d pas au sol" % [h.house_seed, i])


func _check_concurrent(tree: SceneTree, root: Node3D, h: ProceduralHouse) -> void:
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1)
	var p2: CharacterBody3D = _player(players, 2)
	var game: SurvivalGame = SurvivalGame.create(players)
	root.add_child(game)
	await tree.process_frame
	game.items.bind_world(root)
	var keys: Array[String] = LootPlacer.loot_of(h).keys()
	var key: String = keys[keys.size() - 1]
	var found: Array = game.items.loot.available(key)
	check(found.size() == 2, "butin %s indisponible dans le jeu" % key)
	if found.size() != 2:
		return
	var stack: ItemStack = found[0]
	p1.global_position = found[1]
	p2.global_position = found[1]
	game.sync._handle_request(2, &"pickup", [key])
	game.sync._handle_request(1, &"pickup", [key])
	var c1: int = game.items.inventory_of(1).count_of(stack.id)
	var c2: int = game.items.inventory_of(2).count_of(stack.id)
	check(c2 == stack.count and c1 == 0, "ramassage concurrent : %d / %d (%d attendu pour le premier)" % [c1, c2, stack.count])
	check(game.items.loot.taken.has(key) and game.items.loot.pickup_node(key) == null, "butin ramassé encore posé")
	# Arrivée tardive : l'état envoyé contient le butin pris.
	var sent: Array = []
	game.sync.on_public(&"items_state", func(args: Array) -> void: sent.append(args))
	game.sync._apply_public(&"items_state", [PackedStringArray([key]), [], {}])
	check(sent.size() == 1 and game.items.loot.taken.has(key), "état d'arrivée tardive non appliqué")


func _house(tree: SceneTree, parent: Node3D, s: int, pos: Vector3) -> ProceduralHouse:
	var h := ProceduralHouse.new()
	h.name = "House_%d" % s
	h.house_seed = s
	h.build_on_ready = false
	h.position = pos
	parent.add_child(h)
	await h.rebuild_async(func() -> void: await tree.process_frame)
	return h


func _signature(h: ProceduralHouse) -> String:
	var parts: PackedStringArray = []
	for s: LootSpot in LootPlacer.spots_of(h):
		parts.append("%d/%d/%s/%s/%.3f" % [s.index, s.room, s.surface, s.position, s.yaw])
	var loot: Dictionary[String, ItemStack] = LootPlacer.loot_of(h)
	for key: String in loot:
		parts.append("%s=%s" % [key, loot[key].to_array()])
	return ";".join(parts)


func _pickups(h: ProceduralHouse) -> int:
	var n: Node = h.get_node_or_null(^"Loot")
	return n.get_child_count() if n != null else 0


func _player(parent: Node, id: int) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	parent.add_child(p)
	return p
