extends TestCase
## Interactions avec le chien dans une vraie partie (SPEC INT-1 à INT-6, REL-6) : invite, gestes, caresse
## forcée, nourriture (main et sol), accroupi, bandage, balle, armes. Règles pures : test_companion_care_rules.

const PLAYER := preload("res://player/player.tscn")
const DEF := "res://companions/dog/dog.tres"

var _tree: SceneTree
var _root: Node3D
var _game: SurvivalGame
var _dog: Companion
var _care: CompanionCare
var _p1: CharacterBody3D
var _p2: CharacterBody3D
var _said := PackedStringArray()


func run(tree: SceneTree) -> void:
	_tree = tree
	await _open()
	await _check_prompt()
	await _check_reach()
	_check_forced()
	_check_petting()
	_check_feeding()
	await _check_crouch()
	await _check_ground_food()
	_check_bandage()
	await _check_ball()
	await _check_hold()
	_check_weapons()
	_check_farewell()
	_root.queue_free()
	await physics_frames(tree, 2)


# --------------------------------------------------------------------------- partie

func _open() -> void:
	_root = Node3D.new()
	_tree.root.add_child(_root)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	_root.add_child(ground)
	var players := Node3D.new()
	players.name = "Players"
	_root.add_child(players)
	_p1 = _player(players, 1, Vector3(0, 0.02, 1.3))
	_p2 = _player(players, 2, Vector3(12, 0.02, 0))
	_game = SurvivalGame.create(players)
	_root.add_child(_game)
	_game.items.message.connect(func(t: String) -> void: _said.append(t))
	_dog = Companion.create(load(DEF) as CompanionDef, players, _game)
	_dog.rng.seed = 3
	_dog.dog_name = "Rex"
	_root.add_child(_dog)
	_care = CompanionCare.attach(_dog)
	_dog.set_physics_process(false)  # Son cerveau ne tourne que dans les essais qui en ont besoin.
	await physics_frames(_tree, 4)


func _player(parent: Node, id: int, at: Vector3) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	p.position = at
	parent.add_child(p)
	return p


func _bond(peer: int, level_id: StringName) -> void:
	var level: BondLevel = _dog.def.levels[_dog.def.level_index(level_id)]
	var s: BondState = _dog.mind.bonds.state(peer)
	s.affection = level.min_affection + 6.0
	s.trust = level.min_trust + 6.0
	s.familiarity = level.min_familiarity + 6.0
	s.care = 0.0
	s.repeats.clear()
	_dog.mind.bonds.tick(0.0, {})


func _hand(peer: int, stack: ItemStack) -> Inventory:
	var inv: Inventory = _game.items.inventory_of(peer)
	for i: int in inv.size():
		inv.slots[i] = null
	inv.selected = 0
	inv.slots[0] = stack
	_game.items.inventory_changed(peer)
	return inv


## Demande de l'invite, comme E ; la cadence est passée.
func _press(peer: int, action: StringName) -> bool:
	_care._clock += _care.tuning.cooldown + 0.01
	return _care.perform(peer, action)


func _look_at_dog() -> void:
	_p1.global_position = Vector3(0, 0.02, 1.3)
	var head: Node3D = _p1.get_node(^"Head") as Node3D
	head.look_at(_care.touch.hit_center())


func _check_prompt() -> void:
	_look_at_dog()
	await physics_frames(_tree, 2)
	var ray: InteractionRay = _p1.get_node(^"Head/Camera3D/InteractionRay") as InteractionRay
	check(ray.probe() == _care.touch.interactable, "le regard ne trouve pas le chien")
	_hand(1, ItemStack.new(&"conserve"))
	await _tree.process_frame
	await _tree.process_frame
	check(ray.prompt.text().contains("Poser Conserve devant Rex"), "invite à l'écran : « %s »" % ray.prompt.text())
	check(_care.touch.collision_layer == Interactable.LAYER, "la zone du chien bloque")
	# Appui réel, par l'aiguillage du jeu : la demande arrive chez l'hôte.
	var got: Array = _care.touch.net_route_interact(_care.touch.interactable)
	check(got[0] == _care and String(got[1]).begins_with("net_"), "adresse réseau")
	_hand(1, null)


## Les gestes « caresser » (de derrière) et « tendre » (de face) amènent la main sur lui.
func _check_reach() -> void:
	_bond(1, &"connu")
	_dog.mind.needs.add(&"fear", -1.0)
	for id: StringName in [&"pet", &"offer"]:
		_hand(1, ItemStack.new(&"conserve") if id == &"offer" else null)
		_look_at_dog()
		if id == &"offer":
			_p1.global_position.z = -1.5
			_p1.rotation.y = PI
		await physics_frames(_tree, 60)
		_care._check_in = 0.0
		_care.touch.refresh()
		check(_care.touch.interactable.gesture == id, "geste %s au lieu de %s" % [_care.touch.interactable.gesture, id])
		var point: Vector3 = _care.touch._grip.global_position
		_p1.call(&"begin_gesture", id, point)
		await physics_frames(_tree, int(HandActionLibrary.of(id).contact * 120.0) + 1)
		var hand: Node3D = (_p1.call(&"avatar") as PlayerAvatar).fp_arms.props.hand(true)
		var gap: float = hand.global_position.distance_to(point)
		print("  %s : poignet à %.2f m du point touché" % [id, gap])
		check(gap < 0.3, "%s : main à %.2f m du chien" % [id, gap])
		await physics_frames(_tree, 200)
	_p1.rotation.y = 0.0
	_hand(1, null)


## INT-2.
func _check_forced() -> void:
	_bond(1, &"inconnu")
	var stats: SurvivorStats = _game.stats_of_peer(1)
	var hp: float = stats.health
	var before: float = _dog.mind.bonds.state(1).trust + _dog.mind.bonds.state(1).affection
	check(_press(1, CareRules.PET), "caresse refusée sans réaction")
	var warned: float = _dog.mind.bonds.state(1).trust + _dog.mind.bonds.state(1).affection
	check(stats.health == hp and warned < before, "INT-2 : d'abord un grognement, sans dégâts")
	check(_dog.body.voice.speaking() == &"growl", "INT-2 : il ne grogne pas")
	check(not _care.perform(1, CareRules.PET), "cadence non respectée")
	check(_press(1, CareRules.PET), "seconde caresse")
	check(is_equal_approx(stats.health, hp - _care.tuning.snap_damage), "INT-2 : pas de claquement de dents (%.1f)" % stats.health)
	stats.health = _care.tuning.snap_min_health
	_press(1, CareRules.PET)
	check(is_equal_approx(stats.health, _care.tuning.snap_min_health), "un avertissement ne tue pas")
	stats.health = hp
	check(not _press(2, CareRules.PET), "geste accepté à 12 m")


func _check_petting() -> void:
	_bond(1, &"connu")
	_dog.mind.needs.add(&"fear", -1.0)
	var before: float = _dog.mind.bonds.state(1).trust
	check(_press(1, CareRules.PET) and _dog.mind.bonds.state(1).trust > before, "INT-1 : caresse sans effet")
	check(not _press(1, CareRules.BELLY), "ventre gratté alors qu'il est debout")
	_dog.mind.needs.add(&"fear", 1.0)
	check(not _press(1, CareRules.PET) and _press(1, CareRules.CALM), "INT-1 : apeuré, on le calme")
	check(_dog.mind.needs.get_need(&"fear") < 0.9, "calmer n'ôte pas la peur")
	_dog.mind.needs.add(&"fear", -1.0)


func _check_feeding() -> void:
	_bond(1, &"connu")
	_dog.mind.needs.add(&"hunger", 1.0)
	var inv: Inventory = _hand(1, ItemStack.new(&"viande_crue", 2))
	check(_press(1, CareRules.FEED) and inv.get_slot(0).count == 1, "INT-1 : la viande crue n'est pas consommée")
	check(_dog.mind.needs.get_need(&"hunger") < 0.8, "nourri, il a encore aussi faim")
	_dog.mind.needs.add(&"hunger", -1.0)
	check(not _press(1, CareRules.FEED) and inv.get_slot(0).count == 1, "repu, il mange encore")
	_hand(1, null)
	check(not _press(1, CareRules.FEED), "donner sans rien en main")


## INT-4.
func _check_crouch() -> void:
	_bond(1, &"inconnu")
	_look_at_dog()
	var cares: Array[StringName] = []
	var listen := func(peer: int, e: CareEvent) -> void:
		if peer == 1:
			cares.append(e.id)
	_dog.cared.connect(listen)
	await physics_frames(_tree, int(_care.tuning.crouch_interval * 1.5 * 120.0))
	check(not cares.has(&"crouch_near"), "debout, il gagne la confiance d'un accroupi")
	Input.action_press(&"crouch")
	await physics_frames(_tree, int((_care.tuning.crouch_interval * 1.3) * 120.0))
	Input.action_release(&"crouch")
	check(cares.count(&"crouch_near") == 1, "INT-4 : accroupi près de lui : %d soin(s)" % cares.count(&"crouch_near"))
	_dog.cared.disconnect(listen)
	await physics_frames(_tree, 60)


## INT-3 : posé par le joueur 1, mangé quand il s'éloigne ; le bienfait va à lui.
func _check_ground_food() -> void:
	_bond(1, &"inconnu")
	_dog.mind.needs.add(&"hunger", 1.0)
	_p1.global_position = Vector3(0, 0.02, 1.2)
	_p1.rotation.y = 0.0
	_hand(1, ItemStack.new(&"croquettes", 2))
	check(_press(1, CareRules.PLACE), "poser devant lui")
	check(_game.items.dropped.size() == 1 and _game.items.inventory_of(1).get_slot(0).count == 1, "un seul exemplaire posé")
	var key: String = _game.items.dropped.keys()[0]
	check(_game.items.dropped_by.get(key, 0) == 1, "INT-3 : on ne sait plus qui l'a posé")
	_p1.global_position = Vector3(0, 0.02, 11)
	var trust1: float = _dog.mind.bonds.state(1).trust
	var trust2: float = _dog.mind.bonds.state(2).trust
	_dog.set_physics_process(true)
	for i: int in 120 * 14:
		if _game.items.dropped.is_empty():
			break
		await _tree.physics_frame
	_dog.set_physics_process(false)
	check(_game.items.dropped.is_empty() and _game.items.dropped_by.is_empty(), "INT-3 : il n'a pas mangé (%s)" % _dog.activity())
	check(_dog.mind.bonds.state(1).trust > trust1 + 2.0 and _dog.mind.bonds.state(2).trust <= trust2 + 1.0, "INT-3 : bienfait mal attribué")
	# Ce qui n'est pas de la nourriture ne l'intéresse pas.
	_dog.mind.ground_food.clear()
	_hand(2, ItemStack.new(&"planches"))
	_game.items.drop(2, 0)
	_care._watch._smell_food()
	check(_dog.mind.ground_food.is_empty(), "il veut manger des planches")


## INT-1, DAN-6.
func _check_bandage() -> void:
	_look_at_dog()
	_dog.go_down()
	check(_care.situation(1).has(CareSituation.Flag.DOWNED), "blessé grave invisible dans l'invite")
	_hand(1, null)
	check(not _press(1, CareRules.HEAL) and _press(1, CareRules.CALM) and _dog.is_downed(), "soigné sans bandage")
	var inv: Inventory = _hand(1, ItemStack.new(&"bandage"))
	check(_press(1, CareRules.HEAL) and not _dog.is_downed(), "le bandage ne le relève pas")
	check(inv.get_slot(0) == null, "bandage non consommé")
	_bond(1, &"ami")
	var health: float = _dog.mind.health
	_hand(1, ItemStack.new(&"bandage"))
	check(_press(1, CareRules.HEAL) and _dog.mind.health > health and not _dog.body.limping, "blessé, le bandage ne sert à rien")


## INT-4 : lancer, rebond, arrêt, ramassage, gueule.
func _check_ball() -> void:
	_bond(1, &"ami")
	_p1.global_position = Vector3(3, 0.02, 0)
	(_p1.get_node(^"Head") as Node3D).rotation = Vector3.ZERO
	var inv: Inventory = _hand(1, ItemStack.new(&"balle"))
	_game.sync._handle_request(1, &"use", [0])
	for i: int in 60:
		await _tree.physics_frame
	check(inv.get_slot(0) == null and _care.toys.balls.size() == 1, "INT-4 : la balle ne part pas")
	if _care.toys.balls.is_empty():
		return
	var ball: ToyBall = _care.toys.balls.values()[0]
	check(ball.is_in_group(&"companion_toy") and not ball.held() and ball.thrower == 1, "contrat de la balle")
	var lowest: float = INF
	for i: int in 120 * 12:
		lowest = minf(lowest, ball.global_position.y)
		if ball.resting:
			break
		await _tree.physics_frame
	var far: float = ball.global_position.distance_to(_p1.global_position)
	check(ball.resting and far > 4.0 and far < 30.0, "la balle s'arrête à %.1f m (posée : %s)" % [far, ball.resting])
	check(lowest > -0.05, "la balle traverse le sol (%.2f)" % lowest)
	_game.sync._handle_request(1, &"toy_pick", [ball.id])
	check(_care.toys.balls.size() == 1, "ramassée de loin")
	# Dans la gueule : elle suit la tête, et E la reprend.
	ball.take(_dog)
	_dog.mind.toy = ball
	_dog.mind.carrying = &"ball"
	_look_at_dog()
	await physics_frames(_tree, 6)
	var mouth: Vector3 = _dog.to_local(ball.global_position)
	check(ball.held() and mouth.z < -0.4 and mouth.y > 0.3 and mouth.y < 0.9, "balle hors de la gueule %s" % mouth)
	_hand(1, null)
	check(_press(1, CareRules.BALL), "INT-1 : prendre la balle")
	check(inv.get_slot(0) != null and inv.get_slot(0).id == &"balle" and _dog.mind.carrying == &"" and _care.toys.balls.is_empty(), "balle mal reprise")
	# Rapportée et lâchée : la ramasser compte comme un jeu.
	var again: ToyBall = _care.toys.spawn(&"balle", Vector3(0, 0.5, 0.8), Vector3.ZERO, 1)
	again.take(_dog)
	again.release(Vector3(0, 0, 0.8))
	check(not again.held(), "balle non lâchée")
	await physics_frames(_tree, 150)
	_hand(1, null)
	var care: float = _dog.mind.bonds.state(1).care
	_game.sync._handle_request(1, &"toy_pick", [again.id])
	check(_care.toys.balls.is_empty() and _dog.mind.bonds.state(1).care > care, "balle rapportée : ni reprise, ni jeu")


## Caresse maintenue : elle se répète tant que E reste enfoncé.
func _check_hold() -> void:
	_bond(1, &"ami")
	_hand(1, null)
	_look_at_dog()
	var count: Array[int] = [0]
	var listen := func(_peer: int, e: CareEvent) -> void: count[0] += int(e.id == &"pet")
	_dog.cared.connect(listen)
	await physics_frames(_tree, 30)
	Input.action_press(&"interact")
	await physics_frames(_tree, int((_care.tuning.hold_interval * 2.0 + 0.9) * 120.0))
	Input.action_release(&"interact")
	await physics_frames(_tree, 90)
	_dog.cared.disconnect(listen)
	check(count[0] >= 2 and count[0] <= 4, "caresse maintenue : %d en 4 s" % count[0])


## INT-6, REL-6.
func _check_weapons() -> void:
	_dog.mind.health = _dog.def.tuning.health
	_bond(1, &"ami")
	check(not MonsterTargets.all(_tree).has(_care.touch), "le chien compte comme un monstre")
	var eye: Vector3 = (_p1.get_node(^"Head/Camera3D") as Node3D).global_position
	var dir: Vector3 = (_care.touch.hit_center() - eye).normalized()
	_hand(1, ItemStack.new(&"barre_de_fer"))
	var affection: float = _dog.mind.bonds.state(1).affection
	_game.weapons.tick(5.0)
	_game.weapons.attack(1, 0, [eye, dir])
	check(_dog.mind.health < _dog.def.tuning.health, "INT-6 : la barre ne le touche pas")
	check(_dog.mind.bonds.state(1).affection < affection - 20.0 and _dog.mind.hurt_by == _p1, "REL-6 : frappé sans conséquence")
	var health: float = _dog.mind.health
	_game.weapons.tick(5.0)
	_game.weapons.attack(1, 0, [eye, -dir])
	check(_dog.mind.health == health, "touché par un coup dans le dos")
	_hand(1, ItemStack.new(&"bouteille"))
	_game.weapons.tick(5.0)
	_game.weapons.attack(1, 0, [eye, (dir + Vector3.UP * -0.1).normalized()])
	_game.weapons.tick(5.0)
	check(_dog.mind.health < health, "INT-6 : la bouteille lancée ne le touche pas")


func _check_farewell() -> void:
	_dog.die()
	_said.clear()
	check(_press(1, CareRules.FAREWELL) and "".join(_said).contains("Rex"), "INT-1 : pas d'adieu")
	check(not _press(1, CareRules.PET), "on caresse un mort")
