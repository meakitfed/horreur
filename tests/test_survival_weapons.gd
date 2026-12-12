extends TestCase
## Armes : définitions (exemples, geste existant), corps à corps sur un monstre de base (Grand Maigre)
## et un procédural (étourdi puis reprend, fuite), portée, cadence, usure, lancer (vol, coup direct,
## bruit perçu par les deux familles), autorité de l'hôte (marionnette, visée), monsters_killable.

const PLAYER := preload("res://player/player.tscn")
const WEAPONS: Array[StringName] = [&"barre_de_fer", &"couteau", &"bouteille"]


func run(tree: SceneTree) -> void:
	_check_defs()
	await _check_flow(tree)


func _check_defs() -> void:
	check(CharacterRoster.ANIMS.has(&"strike") and CharacterAnimator.GESTURES.has(&"strike"), "geste strike absent")
	for id: StringName in WEAPONS:
		var w: WeaponComponent = WeaponComponent.of(ItemStack.new(id))
		check(w != null, "%s : pas une arme" % id)
		if w != null:
			check(CharacterAnimator.GESTURES.has(w.gesture), "%s : geste inconnu %s" % [id, w.gesture])
			check(w.cooldown > 0.0 and w.stun > 0.0 and w.noise > 0.0, "%s : réglages vides" % id)
	var barre: WeaponComponent = WeaponComponent.of(ItemStack.new(&"barre_de_fer"))
	var couteau: WeaponComponent = WeaponComponent.of(ItemStack.new(&"couteau"))
	var bouteille: WeaponComponent = WeaponComponent.of(ItemStack.new(&"bouteille"))
	check(bouteille.kind == WeaponComponent.Kind.THROW and barre.kind == WeaponComponent.Kind.MELEE, "genres")
	check(couteau.noise < barre.noise and barre.noise < bouteille.noise, "bruits : couteau < barre < bouteille")
	check(couteau.flee > barre.flee and barre.stun > couteau.stun, "couteau fait fuir, barre assomme")
	check(WeaponComponent.of(ItemStack.new(&"conserve")) == null, "une conserve n'est pas une arme")


func _check_flow(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	_floor(root)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1, Vector3(0.0, 0.05, 0.0))
	var p2: CharacterBody3D = _player(players, 2, Vector3(10.0, 0.05, 0.0))
	var tuning: SurvivalTuning = SurvivalRegistry.tuning().duplicate() as SurvivalTuning
	var game: SurvivalGame = SurvivalGame.create(players, tuning)
	root.add_child(game)
	var gm: Monster = MonsterRegistry.DEFS[0].spawn_under(root, "GM", Transform3D(Basis(), Vector3(0.0, 0.0, -1.6)))
	# Aveugle aux joueurs (il ne doit pas saisir le joueur entre deux coups) ; l'ouïe des alertes reste.
	gm.perception.sight_range = 0.0
	gm.perception.sight_range_flashlight = 0.0
	gm.perception.proximity_sense = 0.0
	var pm: ProcMonster = _proc(root, Vector3(10.0, 0.0, -1.2))
	await physics_frames(tree, 2)
	var weapons: SurvivalWeapons = game.weapons
	check(weapons != null and weapons.fx != null and weapons.controller != null, "Weapons absent")
	if weapons == null:
		root.queue_free()
		return
	var targets: Array[Node3D] = MonsterTargets.all(tree)
	check(targets.has(gm) and targets.has(pm), "les deux familles ne sont pas dans le groupe monster")
	var hits: Array[Node3D] = []
	weapons.monster_hit.connect(func(_p: int, t: Node3D, _h: MonsterHit) -> void: hits.append(t))

	# Barre de fer sur le Grand Maigre : dans le vide, cadence, puis coup qui porte.
	var inv1: Inventory = game.items.inventory_of(1)
	inv1.add(ItemStack.new(&"barre_de_fer"))
	game.items.inventory_changed(1)
	var eye1: Vector3 = _eye(p1)
	game.sync._handle_request(1, &"attack", [0, eye1, Vector3.BACK])
	check(hits.is_empty() and gm.state != Monster.HIT, "coup dans le dos qui touche")
	check(not weapons.attack(1, 0, [eye1, Vector3.FORWARD]), "cadence non respectée")
	weapons.tick(1.2)
	var to_gm: Vector3 = (MonsterTargets.center_of(gm) - eye1).normalized()
	game.sync._handle_request(1, &"attack", [0, eye1, to_gm])
	check(hits.has(gm) and gm.state == Monster.HIT, "Grand Maigre non étourdi (état %s)" % gm.state)
	check(WeaponComponent.wear_of(inv1.get_slot(0)) == 2, "usure : %d" % WeaponComponent.wear_of(inv1.get_slot(0)))
	await physics_frames(tree, 60)
	check(gm.state == Monster.HIT and not gm.perception.enabled, "étourdissement trop court")
	var barre: WeaponComponent = WeaponComponent.of(ItemStack.new(&"barre_de_fer"))
	await physics_frames(tree, int((barre.stun + barre.flee + 0.5) * 120.0))
	check(gm.state != Monster.HIT and gm.perception.enabled, "le Grand Maigre ne reprend pas (état %s)" % gm.state)
	# Hors de portée : le monstre à 10 m n'est pas touché.
	weapons.tick(2.0)
	hits.clear()
	gm.global_position = Vector3(0.0, 0.0, -10.0)
	weapons.attack(1, 0, [eye1, (MonsterTargets.center_of(gm) - eye1).normalized()])
	check(hits.is_empty(), "touché hors de portée")
	gm.global_position = Vector3(0.0, 0.0, -1.6)

	# Couteau sur le monstre procédural : étourdi, puis fuit longtemps, puis reprend.
	var inv2: Inventory = game.items.inventory_of(2)
	inv2.add(ItemStack.new(&"couteau"))
	game.items.inventory_changed(2)
	var eye2: Vector3 = _eye(p2)
	var couteau: WeaponComponent = WeaponComponent.of(ItemStack.new(&"couteau"))
	pm.global_position = Vector3(10.0, 0.0, -1.2)  # le bruit de la barre l'a attiré
	weapons.attack(2, 0, [eye2, (MonsterTargets.center_of(pm) - eye2).normalized()])
	check(hits.has(pm) and pm.brain.state == PMBrain.State.STUNNED, "procédural non étourdi (%s)" % pm.brain.state_name())
	await _frames(tree, couteau.stun + 0.3)
	check(pm.brain.state == PMBrain.State.FLEE, "procédural : pas de fuite après le coup (%s)" % pm.brain.state_name())
	await _frames(tree, 3.0)
	check(pm.brain.state == PMBrain.State.FLEE, "procédural : fuite trop courte (%s)" % pm.brain.state_name())
	await _frames(tree, couteau.flee)
	check(pm.brain.state != PMBrain.State.FLEE and pm.brain.state != PMBrain.State.STUNNED, "procédural ne reprend pas")
	# Usure : le couteau casse au dernier coup.
	weapons.tick(1.0)
	inv2.get_slot(0).state[WeaponComponent.WEAR] = couteau.durability - 1
	weapons.attack(2, 0, [eye2, Vector3.FORWARD])
	check(inv2.get_slot(0) == null, "couteau usé non retiré")

	# Autorité : une marionnette ne réagit pas ; une visée loin du joueur est remplacée.
	pm.puppet = true
	check(not pm.apply_hit(MonsterHit.create(eye2, Vector3.FORWARD, 1.0, 0.0, 0.0)), "marionnette touchée")
	pm.puppet = false
	var aim: Array = weapons.aim_of(p1, [Vector3(100.0, 0.0, 0.0), Vector3.FORWARD])
	check((aim[0] as Vector3).distance_to(eye1) < 0.5, "visée lointaine acceptée")
	check(not weapons.attack(2, 0, []), "attaque sans arme acceptée")

	# Lancer : la bouteille vole, se brise, et le bruit attire les deux familles.
	await _frames(tree, 3.0)  # le Grand Maigre a fini de fuir
	weapons.tick(2.0)
	inv1.add(ItemStack.new(&"bouteille", 2))
	game.items.inventory_changed(1)
	var bslot: int = 1
	pm.world.clock += 1.0
	var noise_before: float = pm.world.noise_time
	var down := Vector3(0.3, -1.0, 0.5).normalized()
	check(weapons.attack(1, bslot, [eye1, down]), "lancer refusé")
	check(inv1.get_slot(bslot).count == 1, "bouteille non consommée")
	check(weapons.flying.size() == 1 and weapons.fx.flying_count() == 1, "pas d'objet en vol")
	var land: Vector3 = weapons.flying[0][3]
	var gm_state: StringName = gm.state
	weapons.tick(4.5)
	check(weapons.flying.is_empty(), "bouteille jamais arrivée")
	check(pm.world.noise_time != noise_before and pm.world.noise_position.distance_to(land) < 0.01, "bruit non transmis aux procéduraux")
	check(gm.state == Monster.INVESTIGATE or gm.state != gm_state, "bruit non perçu par le Grand Maigre (%s)" % gm.state)
	# Coup direct sur le Grand Maigre.
	gm.change_state(Monster.WANDER)
	hits.clear()
	var to_gm2: Vector3 = (MonsterTargets.center_of(gm) - eye1).normalized()
	weapons.attack(1, bslot, [eye1, to_gm2])
	check(weapons.flying.size() == 1 and weapons.flying[0][4] == gm, "lancer : Grand Maigre pas sur la trajectoire")
	weapons.tick(1.0)
	check(hits.has(gm) and gm.state == Monster.HIT, "lancer : coup direct sans effet")

	# Monstres tuables (réglage) : PV à 0 -> retiré.
	tuning.monsters_killable = true
	tuning.monster_health = barre.damage * 1.5
	for i: int in 2:
		weapons.tick(2.0)
		gm.attack.active = false
		weapons.attack(1, 0, [eye1, (MonsterTargets.center_of(gm) - eye1).normalized()])
	await tree.process_frame
	check(not is_instance_valid(gm) or gm.is_queued_for_deletion(), "monster_killable : Grand Maigre toujours là")

	root.queue_free()
	await tree.process_frame


## Attend t secondes de jeu (images à 120 i/s).
func _frames(tree: SceneTree, t: float) -> void:
	for i: int in int(t * 120.0):
		await tree.process_frame


func _proc(root: Node3D, pos: Vector3) -> ProcMonster:
	var w := PMWorld.new()
	w.bounds = Rect2(-20.0, -20.0, 40.0, 40.0)
	var m := ProcMonster.new()
	root.add_child(m)
	m.global_position = pos
	w.monsters.append(m)
	m.setup(PMGenome.from_seed(7), w)
	return m


func _eye(p: Node3D) -> Vector3:
	var cam: Node3D = p.get_node(^"Head/Camera3D") as Node3D
	return cam.global_position


func _floor(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 1.0, 100.0)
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
