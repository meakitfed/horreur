extends TestCase
## Interface de la survie (headless) : HUD instancié au-dessus des effets de vue, barre rapide et
## inventaire (Tab) qui reflètent l'inventaire, navigation clavier, ranger / combiner / lâcher par
## demandes à l'hôte, jauges et effets du joueur local, statut d'abri, notifications ; et le guide
## survival/AJOUTER.md : chaque bloc `tres` se charge, chaque bloc `gdscript` compile.

const PLAYER := preload("res://player/player.tscn")
const GUIDE := "res://survival/AJOUTER.md"
const TMP_DIR := "user://ajouter_check"


func run(tree: SceneTree) -> void:
	_check_pure()
	await _check_game(tree)
	_check_guide()


func _check_pure() -> void:
	var r := ShelterReport.new()
	r.total = 3
	r.passed = [&"a", &"b"]
	check(String(CycleHud.shelter_text(null, false, true)[0]) == CycleHud.OUTSIDE_SUN, "abri : dehors au soleil")
	check(String(CycleHud.shelter_text(r, false, false)[0]) == CycleHud.UNSAFE % "2/3", "abri : maison peu sûre")
	r.passed.append(&"c")
	check(String(CycleHud.shelter_text(r, false, false)[0]).begins_with("Maison sûre (3/3)"), "abri : sûre non barricadée")
	check(String(CycleHud.shelter_text(r, true, true)[0]) == CycleHud.SAFE_SHUT, "abri : barricadé")
	check(StatusHud.is_low("health", 0.2, 0.25) and not StatusHud.is_low("health", 0.5, 0.25), "santé basse")
	check(StatusHud.is_low("fatigue", 0.9, 0.25) and not StatusHud.is_low("fatigue", 0.2, 0.25), "fatigue haute")
	check(StatusHud.badge_text([&"x", 2, 45.0, "Ivresse", false, Color.WHITE]) == "Ivresse ×2  45 s", "texte d'effet")
	check(HudStyle.duration(125.0) == "2:05", "durée lisible")
	var stack := EffectStack.new()
	stack.apply(SurvivalRegistry.effect(&"ivresse"), 2)
	var b: Array = SurvivorStats.effect_badges(stack)
	check(b.size() == 1 and int(b[0][1]) == 2 and String(b[0][3]) == "Ivresse", "badges d'effets : %s" % [b])
	var inv := Inventory.new(4)
	inv.add(ItemStack.new(&"conserve", 4))
	inv.slots[1] = ItemStack.new(&"conserve", 3)
	check(inv.move(1, 0) and inv.get_slot(0).count == 5 and inv.get_slot(1).count == 2, "ranger : pile complétée")
	inv.slots[2] = ItemStack.new(&"planches", 1)
	check(inv.move(2, 0) and inv.get_slot(0).id == &"planches" and inv.get_slot(2).id == &"conserve", "ranger : échange")
	check(inv.move(1, 3) and inv.get_slot(1) == null and inv.get_slot(3).count == 2, "ranger : case vide")


func _check_game(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	_floor(root)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1, Vector3(0.0, 0.05, 0.0))
	var game: SurvivalGame = SurvivalGame.create(players)
	root.add_child(game)
	await physics_frames(tree, 5)
	var ui: InventoryScreen = game.inventory_screen
	check(game.status_hud != null and game.notifications != null and ui != null and game.cycle_hud != null, "HUD incomplet")
	if ui == null or game.status_hud == null:
		root.queue_free()
		return
	for layer: CanvasLayer in [game.hotbar, game.status_hud, game.cycle_hud, game.notifications, ui]:
		check(layer.layer > game.perception_fx.layer, "%s sous les effets de vue" % layer.name)
	check(InputMap.has_action(&"inventory") and InputMap.has_action(&"combine"), "actions inventory / combine absentes")

	# Inventaire reflété : barre rapide et écran Tab.
	var items: SurvivalItems = game.items
	var inv: Inventory = items.inventory_of(1)
	inv.add(ItemStack.new(&"conserve", 2))
	inv.add(ItemStack.new(&"planches", 1))
	items.inventory_changed(1)
	check(game.hotbar.slots[0].text == "Conserve ×2" and game.hotbar.slots[1].text == "Planches et clous", "barre rapide : %s" % game.hotbar.slots[0].text)
	ui.open()
	check(ui.is_open() and not bool(p1.get(&"input_enabled")), "inventaire ouvert : joueur non figé")
	check(ui.slot_texts()[0].contains("Conserve ×2") and ui.detail_title.text == "Conserve ×2", "inventaire : %s" % ui.slot_texts()[0])
	check(ui.detail_body.text.contains(ItemDetails.CAN_USE), "détail de la conserve : %s" % ui.detail_body.text)

	# Navigation clavier : droite, bas, haut.
	ui.handle_key(_key(KEY_RIGHT))
	check(ui.cursor == 1 and ui.detail_title.text == "Planches et clous", "flèche droite : %d" % ui.cursor)
	ui.handle_key(_key(KEY_DOWN))
	check(ui.cursor == 1 + InventoryScreen.COLUMNS, "flèche bas : %d" % ui.cursor)
	ui.handle_key(_key(KEY_UP))
	check(ui.cursor == 1, "flèche haut : %d" % ui.cursor)

	# Ranger : C sur les planches, droite, Entrée -> déplacées en case 3.
	ui.handle_key(_key(KEY_C))
	check(ui.combining == 1, "combiner non commencé")
	ui.handle_key(_key(KEY_RIGHT))
	ui.handle_key(_key(KEY_ENTER))
	check(ui.combining == -1 and inv.get_slot(1) == null and inv.get_slot(2) != null and inv.get_slot(2).id == &"planches", "ranger : %s" % [inv.to_array()])

	# Entrée sur la conserve : prise en main (et prise demandée).
	ui.cursor = 0
	ui.handle_key(_key(KEY_ENTER))
	check(inv.selected == 0, "Entrée : objet non pris en main")

	# Combiner dans l'inventaire : recette au sol seulement -> message ; recette in_inventory -> faite.
	inv.slots[4] = ItemStack.new(&"rechaud")
	inv.slots[5] = ItemStack.new(&"viande_crue", 1)
	items.inventory_changed(1)
	ui.combining = 4
	ui.finish_combine(5)
	check(game.notifications.texts().size() > 0 and game.notifications.texts()[-1].begins_with("Posez d'abord"), "message « posez d'abord » : %s" % [game.notifications.texts()])
	var quick := ItemRecipe.new()
	quick.id = &"test_cuire_sac"
	quick.prompt = "Cuire"
	quick.tool_tag = &"heat_source"
	quick.target_tag = &"raw_food"
	quick.done_state = "cooked"
	quick.seconds = 0.1
	quick.in_inventory = true
	var cook := SetStateAction.new()
	cook.values = {"cooked": true}
	quick.actions = [cook]
	game.recipes.recipes.push_front(quick)
	ui.combining = 5
	ui.finish_combine(4)
	check(game.recipes.jobs.has(1), "combiner : travail non lancé")
	game.recipes.tick(1.0)
	check(inv.get_slot(5) != null and bool(inv.get_slot(5).state.get("cooked", false)), "combiner : viande non cuite")
	game.recipes.recipes.erase(quick)

	# Lâcher (X) puis fermer (Échap).
	ui.cursor = 2
	ui.handle_key(_key(KEY_X))
	await tree.process_frame
	check(inv.get_slot(2) == null and items.dropped.size() == 1, "X : objet non lâché")
	ui.handle_key(_key(KEY_ESCAPE))
	check(not ui.is_open() and bool(p1.get(&"input_enabled")), "Échap : inventaire non fermé")

	# État : jauges et effets du joueur local.
	var stats: SurvivorStats = game.local_stats()
	stats.health = 20.0
	game.apply_effect(1, &"ivresse", 2)
	await physics_frames(tree, 40)
	var v: Dictionary = game.status_hud.values()
	check(absf(float(v.get("health", 0.0)) - 0.2) < 0.02, "jauge de santé : %s" % [v])
	var texts: PackedStringArray = game.status_hud.effect_texts()
	check(texts.size() == 1 and texts[0].contains("Ivresse ×2"), "effets affichés : %s" % [texts])

	# Notifications : un doublon relance, le maximum est respecté.
	var n: Notifications = game.notifications
	for l: Label in n.lines.duplicate():
		l.queue_free()
	n.lines.clear()
	n._left.clear()
	n.push("A")
	n.push("A")
	check(n.texts().size() == 1, "notification doublée")
	for t: String in ["B", "C", "D", "E"]:
		n.push(t)
	check(n.texts().size() == game.tuning.notify_max and n.texts()[-1] == "E", "notifications : %s" % [n.texts()])

	root.queue_free()
	await tree.process_frame


## Chaque bloc ```tres du guide se charge en ressource scriptée, chaque bloc ```gdscript compile.
func _check_guide() -> void:
	var text: String = FileAccess.get_file_as_string(GUIDE)
	check(text != "", "guide absent : " + GUIDE)
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	var n_tres: int = 0
	var n_gd: int = 0
	var parts: PackedStringArray = text.split("```")
	for i: int in range(1, parts.size(), 2):
		var block: String = parts[i]
		var lang: String = block.get_slice("\n", 0).strip_edges()
		var body: String = block.substr(block.find("\n") + 1)
		if lang == "tres":
			n_tres += 1
			var path: String = "%s/bloc_%d.tres" % [TMP_DIR, i]
			var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
			f.store_string(body)
			f.close()
			var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			check(res != null and res.get_script() != null and res.get(&"id") != &"", "guide : bloc tres n°%d invalide" % n_tres)
			DirAccess.remove_absolute(path)
		elif lang == "gdscript":
			n_gd += 1
			var s := GDScript.new()
			s.source_code = body.replace("class_name ", "# class_name ")
			check(s.reload() == OK, "guide : bloc gdscript n°%d ne compile pas" % n_gd)
	DirAccess.remove_absolute(TMP_DIR)
	check(n_tres >= 11 and n_gd >= 4, "guide : %d blocs tres, %d gdscript" % [n_tres, n_gd])


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	return e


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
