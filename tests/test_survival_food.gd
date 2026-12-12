extends TestCase
## Nourriture et maladies : définitions (maladies, pilules + et −), maladies tirées à la création
## (déterministe), recettes (cuisson retire les maladies removed_by_cooking, déjà cuit = plus de
## recette, Transform, ConsumeTool), faim et famine, puis circuit hôte sur de vrais joueurs : manger
## (durée, interruption), cru -> malade, cuit au réchaud (invite « Cuire ») -> non, vacciné -> non,
## stades puis guérison, remède, pilules (effets + et −, mélange des couleurs par la graine).

const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	_check_defs()
	_check_init_state()
	_check_recipes()
	await _check_flow(tree)


func _check_defs() -> void:
	for d: DiseaseDef in SurvivalRegistry.DISEASES:
		check(not d.stages.is_empty() and d.name != "", "%s : sans stade ou sans nom" % d.id)
		check(SurvivalRegistry.disease(d.id) == d, "%s : introuvable par id" % d.id)
		for s: DiseaseStage in d.stages:
			for m: StatModifier in s.modifiers:
				check(Stat.is_known(m.stat), "%s : stat inconnue %s" % [d.id, m.stat])
	var sal: DiseaseDef = SurvivalRegistry.disease(&"salmonelle")
	check(sal != null and sal.removed_by_cooking and sal.vaccine_tag == &"vaccin_digestif", "salmonelle")
	check(SurvivalRegistry.disease(&"vers") != null, "vers absents")
	if sal != null:
		check(sal.stage_at(0.0) == -1 and sal.stage_at(sal.incubation + 1.0) == 0, "incubation puis stade 0")
		check(sal.stage_at(sal.total_duration() + 1.0) == sal.stages.size(), "guérison après le dernier stade")
		check(sal.stage_effect(1).id == &"salmonelle/1" and sal.stage_effect(1).tags.has(DiseaseDef.TAG), "effet de stade")
	var viande: FoodComponent = SurvivalRegistry.item(&"viande_crue").component(FoodComponent) as FoodComponent
	check(viande != null and viande.diseases.size() >= 2, "viande crue sans maladies possibles")
	var vaccin: ItemDef = SurvivalRegistry.item(&"vaccin_digestif")
	check(vaccin != null and vaccin.component(VaccineComponent) != null and SurvivalFood.is_consumable(vaccin), "vaccin")
	for id: StringName in [&"pilule_rouge", &"pilule_bleue", &"pilule_jaune"]:
		var d: ItemDef = SurvivalRegistry.item(id)
		check(d != null and d.has_tag(SurvivalFood.PILL_TAG), "%s absente ou sans tag pilule" % id)
		if d == null:
			continue
		var food: FoodComponent = d.component(FoodComponent) as FoodComponent
		var consume: ConsumeComponent = d.component(ConsumeComponent) as ConsumeComponent
		check(food != null and food.nutrition >= 40.0, "%s : pas assez nourrissante" % id)
		check(consume != null and not consume.effects.is_empty(), "%s : sans effet" % id)
		if consume == null or consume.effects.is_empty():
			continue
		var vision := false
		var body := false
		for m: StatModifier in consume.effects[0].modifiers:
			check(Stat.is_known(m.stat), "%s : stat inconnue %s" % [id, m.stat])
			vision = vision or String(m.stat).begins_with("vision_")
			body = body or not String(m.stat).begins_with("vision_")
		check(vision and body, "%s : il faut un + (corps/ouïe) et un − (vue)" % id)


func _check_init_state() -> void:
	var def: ItemDef = SurvivalRegistry.item(&"viande_crue")
	var with: int = 0
	for i: int in 40:
		var a := ItemStack.new(def.id)
		var b := ItemStack.new(def.id)
		var ra := RandomNumberGenerator.new()
		ra.seed = i
		var rb := RandomNumberGenerator.new()
		rb.seed = i
		for c: ItemComponent in def.components:
			c.init_state(a, ra)
			c.init_state(b, rb)
		check(a.state.recursive_equal(b.state, 4), "maladies non déterministes (graine %d)" % i)
		if not FoodComponent.diseases_of(a).is_empty():
			with += 1
	check(with > 5 and with < 40, "maladies tirées : %d / 40" % with)
	check(ItemStack.new(&"viande_crue", 1, {"cooked": true}).label() == "Viande cuite", "nom une fois cuit")


func _check_recipes() -> void:
	var cuire: ItemRecipe = SurvivalRegistry.RECIPES[0]
	var tool := ItemStack.new(&"rechaud")
	var raw := ItemStack.new(&"viande_crue", 2, {"diseases": [&"salmonelle", &"vers"]})
	check(SurvivalRecipes.recipe_for(tool, raw) == cuire, "cuire : réchaud + viande crue")
	check(SurvivalRecipes.recipe_for(tool, ItemStack.new(&"conserve")) == null, "cuire une conserve")
	check(SurvivalRecipes.recipe_for(ItemStack.new(&"planches"), raw) == null, "cuire sans source de chaleur")
	var ctx := RecipeContext.new(tool)
	var out: ItemStack = cuire.apply(raw, ctx)
	check(out.count == 2 and bool(out.state.get("cooked", false)) and FoodComponent.diseases_of(out).is_empty(), "cuisson : %s" % [out.to_array()])
	check(not FoodComponent.diseases_of(raw).is_empty(), "la pile d'origine a été modifiée")
	check(SurvivalRecipes.recipe_for(tool, out) == null, "déjà cuit : recette encore proposée")
	var tr := TransformAction.new()
	tr.item = SurvivalRegistry.item(&"conserve")
	var ct := ConsumeToolAction.new()
	ct.count = 2
	var t2: ItemStack = ct.apply(tr.apply(raw.copy(), ctx), ctx)
	check(t2.id == &"conserve" and t2.count == 2 and t2.state.is_empty() and ctx.tool_used == 2, "Transform / ConsumeTool")


func _check_flow(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	_floor(root)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1, Vector3(0.0, 0.05, 0.0))
	var p2: CharacterBody3D = _player(players, 2, Vector3(5.0, 0.05, 0.0))
	var game: SurvivalGame = SurvivalGame.create(players)
	root.add_child(game)
	await physics_frames(tree, 3)
	var food: SurvivalFood = game.food
	var items: SurvivalItems = game.items
	check(food != null and game.recipes != null, "Food ou Recipes absents")
	if food == null or game.recipes == null:
		root.queue_free()
		return
	food.rng.seed = 7
	var s1: SurvivorStats = game.stats_of_peer(1)
	var s2: SurvivorStats = game.stats_of_peer(2)
	var eat: float = game.tuning.eat_seconds + 0.05

	# Faim et famine.
	s1.satiety = 50.0
	s1._tick_hunger(60.0)
	check(is_equal_approx(s1.satiety, 50.0 - game.tuning.hunger_per_min), "faim : %.2f" % s1.satiety)
	s1.satiety = 0.0
	s1.health = 50.0
	s1._tick_hunger(10.0)
	check(s1.is_starving() and s1.health < 50.0, "famine sans perte de PV")
	s1.health = game.tuning.max_health

	# Manger cru (avec salmonelle) : durée, satiété, un exemplaire en moins, malade.
	var inv1: Inventory = items.inventory_of(1)
	inv1.add(ItemStack.new(&"viande_crue", 2, {"diseases": [&"salmonelle"]}))
	inv1.add(ItemStack.new(&"conserve", 1))
	items.inventory_changed(1)
	items.select(0)
	game.sync._handle_request(1, &"use", [0])
	check(food.eating.has(1), "la prise n'a pas commencé")
	food.tick(eat * 0.5)
	check(inv1.get_slot(0).count == 2, "mangé avant la fin de la prise")
	food.tick(eat)
	check(inv1.get_slot(0).count == 1 and s1.satiety > 30.0, "mangé : %d, satiété %.1f" % [inv1.get_slot(0).count, s1.satiety])
	check(food.carrier_of(1).has(&"salmonelle"), "cru avec salmonelle : pas malade (graine du RNG à changer ?)")

	# Interruption : changer d'objet en main pendant la prise.
	game.sync._handle_request(1, &"use", [0])
	items.select(1)
	food.tick(eat)
	check(not food.eating.has(1) and inv1.get_slot(0).count == 1, "prise non interrompue")
	items.select(0)

	# Stades : incubation, stade 0 (effet), puis guérison naturelle.
	var sal: DiseaseDef = SurvivalRegistry.disease(&"salmonelle")
	food.tick(sal.incubation + 1.0)
	check(s1.effects.has(&"salmonelle/0"), "stade 0 non appliqué")
	food.tick(sal.stages[0].duration)
	check(s1.effects.has(&"salmonelle/1") and s1.effects.first(&"salmonelle/0").removing, "passage au stade 1")
	s1.effects.tick(20.0)
	check(s1.stat(Stat.VISION_BLUR) > 0.2 and s1.stat(Stat.STAMINA_MAX) < 0.8, "fièvre sans effet sur la vue / l'endurance")
	food.tick(sal.total_duration())
	check(not food.carrier_of(1).has(&"salmonelle"), "salmonelle non guérie après le dernier stade")
	s1.effects.tick(60.0)
	check(not s1.effects.has_tag(DiseaseDef.TAG), "symptômes restés après guérison")

	# Remède (tag antibiotique) : guérit tout de suite.
	food.carrier_of(1).infect(sal)
	var cure := CureComponent.new()
	cure.cures = [&"antibiotique"]
	cure.on_consume(ConsumeContext.new(1, ItemStack.new(&"conserve"), s1, food))
	check(not food.carrier_of(1).has(&"salmonelle"), "remède sans effet")

	# Réchaud posé : invite « Cuire », cuisson après la durée, plus de maladie, cuit = sain.
	inv1.add(ItemStack.new(&"rechaud"))
	items.inventory_changed(1)
	var rslot: int = _slot_of(inv1, &"rechaud")
	items.select(rslot)
	items.request_drop(rslot)
	var key: String = items.dropped.keys()[0] if not items.dropped.is_empty() else ""
	items.select(0)
	var rechaud: ItemStack = ItemStack.new(&"rechaud")
	check(items.prompt_for(rechaud) == "Cuire Viande crue", "invite : %s" % items.prompt_for(rechaud))
	items.net_pickup(key)
	check(game.recipes.jobs.has(1) and items.dropped.has(key), "la cuisson n'a pas commencé (ou réchaud ramassé)")
	game.recipes.tick(4.0)
	check(not bool(inv1.get_slot(0).state.get("cooked", false)), "cuit trop tôt")
	game.recipes.tick(4.5)
	var cooked: ItemStack = inv1.get_slot(0)
	check(cooked != null and cooked.label() == "Viande cuite" and FoodComponent.diseases_of(cooked).is_empty(), "cuisson : %s" % [cooked.to_array() if cooked != null else null])
	check(items.prompt_for(rechaud).begins_with("Ramasser"), "déjà cuit : invite « %s »" % items.prompt_for(rechaud))
	food.consume(1, ItemStack.new(&"viande_crue", 1, cooked.state))
	check(food.carrier_of(1).ids().is_empty(), "cuit au réchaud : malade quand même")

	# Vacciné : la viande crue ne rend pas malade.
	food.consume(2, ItemStack.new(&"vaccin_digestif"))
	check(s2.effects.has_tag(&"vaccin_digestif"), "vaccin : pas d'immunité")
	for i: int in 10:
		food.consume(2, ItemStack.new(&"viande_crue", 1, {"diseases": [&"salmonelle", &"vers"]}))
	check(food.carrier_of(2).ids().is_empty(), "vacciné : malade quand même")

	# Pilules : nourrissent énormément, un + et un −.
	s2.satiety = 10.0
	food.consume(2, ItemStack.new(&"pilule_rouge"))
	s2.effects.tick(10.0)
	check(s2.satiety >= 60.0, "pilule peu nourrissante : %.1f" % s2.satiety)
	check(s2.stat(Stat.STAMINA_MAX) > 1.3 and s2.stat(Stat.VISION_DOUBLE) > 0.3, "pilule rouge : endurance %.2f, double %.2f" % [s2.stat(Stat.STAMINA_MAX), s2.stat(Stat.VISION_DOUBLE)])
	food.consume(2, ItemStack.new(&"pilule_jaune"))
	s2.effects.tick(10.0)
	check(s2.stat(Stat.MOVE_MUL) > 1.1 and s2.stat(Stat.VISION_TUNNEL) > 0.3, "pilule jaune")

	# Mélange des couleurs : permutation, déterministe, différente selon la graine.
	var a: Dictionary[ItemDef, ItemDef] = SurvivalFood.pill_shuffle(42)
	check(a == SurvivalFood.pill_shuffle(42) and a.size() == 3, "mélange non déterministe")
	var distinct: Dictionary[ItemDef, bool] = {}
	for d: ItemDef in a:
		distinct[a[d]] = true
	check(distinct.size() == a.size(), "mélange : pas une permutation")
	var moved := false
	for sd: int in 20:
		var m: Dictionary[ItemDef, ItemDef] = SurvivalFood.pill_shuffle(sd)
		for d: ItemDef in m:
			moved = moved or m[d] != d
	check(moved, "mélange jamais différent de l'identité")
	check(food.pill_source(SurvivalRegistry.item(&"pilule_bleue")) == SurvivalRegistry.item(&"pilule_bleue"), "mélange actif par défaut")

	root.queue_free()
	await tree.process_frame


func _floor(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 1.0, 100.0)
	col.shape = box
	body.add_child(col)
	body.position = Vector3(0.0, -0.5, 0.0)
	parent.add_child(body)


func _slot_of(inv: Inventory, id: StringName) -> int:
	for i: int in inv.size():
		var s: ItemStack = inv.get_slot(i)
		if s != null and s.id == id:
			return i
	return -1


func _player(parent: Node, id: int, pos: Vector3) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	p.position = pos
	parent.add_child(p)
	return p
