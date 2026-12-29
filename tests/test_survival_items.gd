extends TestCase
## Objets de la survie : piles (fusion selon l'état, max_stack), inventaire (ajout, retrait, plein,
## forme réseau), définitions d'exemple (composants), et circuit hôte complet sur de vrais joueurs :
## choix de la main (objet en main visible), lâcher (X), ramassage (portée, plein, déjà pris),
## ramassage concurrent d'un objet lâché (un seul gagnant), interaction directe d'un Pickup.

const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	_check_defs()
	_check_inventory()
	await _check_flow(tree)


func _check_defs() -> void:
	for d: ItemDef in SurvivalRegistry.ITEMS:
		check(d.name != "" and d.max_stack >= 1, "%s : nom ou max_stack invalide" % d.id)
		check(not d.components.has(null), "%s : composant nul" % d.id)
		check(SurvivalRegistry.item(d.id) == d, "%s : introuvable par id" % d.id)
	var planches: ItemDef = SurvivalRegistry.item(&"planches")
	var rechaud: ItemDef = SurvivalRegistry.item(&"rechaud")
	var viande: ItemDef = SurvivalRegistry.item(&"viande_crue")
	var conserve: ItemDef = SurvivalRegistry.item(&"conserve")
	check(planches != null and planches.component(BarricadeComponent) != null, "planches sans Barricade")
	check(rechaud != null and rechaud.component(HeatSourceComponent) != null and rechaud.has_tag(&"heat_source"), "réchaud sans HeatSource")
	var food: FoodComponent = viande.component(FoodComponent) as FoodComponent if viande != null else null
	check(food != null and food.raw and viande.has_tag(&"raw_food"), "viande crue sans Food cru")
	check(conserve != null and conserve.component(FoodComponent) != null, "conserve sans Food")
	for table: LootTable in SurvivalRegistry.LOOT:
		for e: LootEntry in table.entries:
			check(e.item != null and SurvivalRegistry.item(e.item.id) == e.item, "%s : objet non enregistré" % table.id)
	check(SurvivalRegistry.loot_table_for(HousePlan.RoomType.KITCHEN, LootSpot.FLOOR).id == &"cuisine", "table de la cuisine")
	check(SurvivalRegistry.loot_table_for(HousePlan.RoomType.BEDROOM, LootSpot.FURNITURE).id == &"sejour", "table des chambres et salons")
	check(SurvivalRegistry.loot_table_for(HousePlan.RoomType.STORAGE, LootSpot.FURNITURE).id == &"autre", "table par défaut")


func _check_inventory() -> void:
	var inv := Inventory.new(3)
	check(inv.add(ItemStack.new(&"conserve", 7)) == 0, "7 conserves refusées")
	check(inv.get_slot(0).count == 5 and inv.get_slot(1).count == 2, "piles de conserves : max_stack 5 non respecté")
	var cooked := ItemStack.new(&"viande_crue", 1, {"cooked": true})
	check(inv.add(ItemStack.new(&"conserve", 3)) == 0 and inv.get_slot(1).count == 5, "pile incomplète non complétée")
	check(inv.add(cooked) == 0 and inv.is_full(), "inventaire non plein")
	check(not inv.can_add(ItemStack.new(&"viande_crue")), "pile d'état différent fusionnée")
	check(inv.add(ItemStack.new(&"planches", 2)) == 2, "ajout dans un inventaire plein")
	check(inv.count_of(&"conserve") == 10, "count_of")
	var out: ItemStack = inv.remove(0, 2)
	check(out != null and out.count == 2 and inv.get_slot(0).count == 3, "retrait partiel")
	check(inv.remove(2).count == 1 and inv.get_slot(2) == null and not inv.is_full(), "retrait complet")
	check(inv.remove(2) == null, "retrait d'un emplacement vide")
	inv.select(4)
	check(inv.selected == 1, "sélection hors bornes non bouclée")
	var copy := Inventory.new(1)
	copy.apply_array(inv.to_array())
	check(copy.size() == 3 and copy.selected == 1 and copy.count_of(&"conserve") == 8, "forme réseau")
	check(ItemStack.new(&"conserve", 3).label() == "Conserve ×3", "étiquette %s" % ItemStack.new(&"conserve", 3).label())


func _check_flow(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	_floor(root)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1, Vector3(0.0, 0.05, 0.0))
	var p2: CharacterBody3D = _player(players, 2, Vector3(20.0, 0.05, 0.0))
	var game: SurvivalGame = SurvivalGame.create(players)
	root.add_child(game)
	await physics_frames(tree, 5)
	var items: SurvivalItems = game.items
	check(items != null and game.hotbar != null, "SurvivalItems ou barre rapide absents")
	if items == null:
		root.queue_free()
		return
	var inv1: Inventory = items.inventory_of(1)
	check(inv1.size() == game.tuning.inventory_slots, "taille d'inventaire")
	inv1.add(ItemStack.new(&"conserve", 2))
	inv1.add(ItemStack.new(&"planches", 1))
	items.inventory_changed(1)
	items.select(0)
	check(items.held.get(1, &"") == &"conserve" and HeldItemView.held_on(p1) != null, "objet en main non montré")
	check(game.hotbar.held_label.text == "Conserve ×2", "barre rapide : %s" % game.hotbar.held_label.text)
	items.select(1)
	check(items.held.get(1, &"") == &"planches", "changement de main")

	# Lâcher : l'objet quitte l'inventaire et tombe au sol devant le joueur.
	items.select(0)
	items.request_drop(0)
	await tree.process_frame
	check(inv1.get_slot(0) == null and items.dropped.size() == 1, "lâcher : inventaire %s, au sol %d" % [inv1.to_array(), items.dropped.size()])
	check(items.held.get(1, &"x") == &"", "main non vidée après le lâcher")
	var key: String = items.dropped.keys()[0] if not items.dropped.is_empty() else ""
	var node: Pickup = items.dropped_node(key)
	check(node != null and node.global_position.distance_to(p1.global_position) < 1.5 and absf(node.global_position.y) < 0.1, "objet lâché mal placé")

	# Ramassage par le joueur 2 : trop loin, puis à portée.
	var msgs: Array[String] = []
	items.message.connect(func(t: String) -> void: msgs.append(t))
	game.sync._handle_request(2, &"pickup", [key])
	check(items.dropped.has(key) and items.inventory_of(2).is_empty(), "ramassé de trop loin")
	p2.global_position = p1.global_position + Vector3(1.0, 0.0, 0.0)
	game.sync._handle_request(2, &"pickup", [key])
	check(not items.dropped.has(key) and items.dropped_node(key) == null, "objet ramassé encore au sol")
	check(items.inventory_of(2).count_of(&"conserve") == 2, "objet non reçu par le joueur 2")
	game.sync._handle_request(1, &"pickup", [key])
	check(msgs.has(SurvivalItems.MSG_GONE), "pas de message « déjà pris »")

	# Ramassage concurrent : deux demandes pour le même objet, un seul gagnant.
	game.sync._handle_request(2, &"drop", [0])
	key = items.dropped.keys()[0] if not items.dropped.is_empty() else ""
	game.sync._handle_request(1, &"pickup", [key])
	game.sync._handle_request(2, &"pickup", [key])
	var c1: int = items.inventory_of(1).count_of(&"conserve")
	var c2: int = items.inventory_of(2).count_of(&"conserve")
	check(c1 + c2 == 2 and (c1 == 0 or c2 == 0), "ramassage concurrent : %d + %d" % [c1, c2])

	# Inventaire plein : refusé, l'objet reste.
	var inv2: Inventory = items.inventory_of(2)
	for i: int in inv2.size():
		inv2.add(ItemStack.new(&"rechaud"))
	game.sync._handle_request(1, &"drop", [1])
	key = items.dropped.keys()[0] if not items.dropped.is_empty() else ""
	game.sync._handle_request(2, &"pickup", [key])
	check(items.dropped.has(key), "ramassé dans un inventaire plein")

	# Interaction directe (sans aiguillage réseau) par le joueur local.
	var router: Callable = Interactable.router
	Interactable.router = Callable()
	node = items.dropped_node(key)
	check(node != null and node.interactable.prompt.begins_with("Ramasser"), "invite de ramassage")
	if node != null:
		Interactable.request(node.interactable, p1)
	check(not items.dropped.has(key) and items.inventory_of(1).count_of(&"planches") == 1, "interaction de ramassage sans effet")
	check(node != null and node.net_route_interact(node.interactable) == [items, &"net_pickup", [key]], "adresse réseau du ramassage")
	Interactable.router = router

	root.queue_free()
	await tree.process_frame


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
