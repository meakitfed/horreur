extends "res://tests/companion_body_case.gd"
## Le chien sur deux machines reliées en ENet dans ce processus (TEC-1) : arrivée tardive, marionnette sans
## cerveau, position, attitude, gestes et voix, relation, invite, demandes et paroles du client, messages (MAI-6,
## DAN-7), blessure et mort, départ du maître (MAI-5), nouveau monde, fin de partie.

const PORT: int = 24833
const PLAYER := preload("res://player/player.tscn")
const HOST := "ChienHote"
const CLIENT := "ChienClient"


## Une machine : joueurs, survie, chiens, paroles, sous sa propre racine.
class Machine extends Node3D:
	var players := Node3D.new()
	var game: SurvivalGame
	var dogs: CompanionGame
	var speech: SpeechBus
	var said := PackedStringArray()

	func _ready() -> void:
		players.name = "Players"
		add_child(players)

	func open(ids: Array[int]) -> void:
		for id: int in ids:
			var p: CharacterBody3D = PLAYER.instantiate()
			p.name = str(id)
			p.set_multiplayer_authority(id)
			p.position = Vector3(0, 0.02, 3) if id != 1 else Vector3(9, 0.02, 9)
			players.add_child(p)
			p.set_physics_process(false)
		game = SurvivalGame.create(players)
		add_child(game)
		game.items.message.connect(func(t: String) -> void: said.append(t))
		game.director.process_mode = Node.PROCESS_MODE_DISABLED
		dogs = CompanionGame.create(players, game)
		dogs.rng.seed = 4
		add_child(dogs)
		speech = SpeechBus.create(players)
		add_child(speech)

	func heard(text: String) -> bool:
		for t: String in said:
			if t.contains(text):
				return true
		return false


var _host: Machine
var _client: Machine
var _id: int = 0
var _dog_h: Companion
var _dog_c: Companion


func run(tree: SceneTree) -> void:
	_tree = tree
	_world = Node3D.new()
	tree.root.add_child(_world)
	_ground()
	_flat_navmesh()
	var ready_before: PackedInt32Array = NetPeers.world_ready
	NetPeers.world_ready = PackedInt32Array()
	var server := ENetMultiplayerPeer.new()
	var peer := ENetMultiplayerPeer.new()
	check(server.create_server(PORT) == OK and peer.create_client("127.0.0.1", PORT) == OK, "ENet local indisponible")
	_id = peer.get_unique_id()
	_host = _side(HOST, server)
	_client = _side(CLIENT, peer)
	check(await _until(func() -> bool: return _host.multiplayer.get_peers().has(_id) and _client.multiplayer.get_peers().has(1)), "client non relié")
	_host.open([1, _id] as Array[int])
	_client.open([1, _id] as Array[int])
	await _test_late_join()
	if _dog_c != null:
		await _test_motion()
		await _test_bond()
		await _test_requests()
		await _test_wounds()
		await _test_new_world()
		await _test_leaving(peer)
	NetPeers.world_ready = ready_before
	_close_machine(_client)
	_close_machine(_host)
	peer.close()
	server.close()
	_world.queue_free()
	await physics_frames(tree, 2)


func _side(side_name: String, peer: MultiplayerPeer) -> Machine:
	var api := SceneMultiplayer.new()
	_tree.set_multiplayer(api, NodePath("/root/" + side_name))
	api.multiplayer_peer = peer
	var s := Machine.new()
	s.name = side_name
	_tree.root.add_child(s)
	return s


func _close_machine(side: Variant) -> void:
	if is_instance_valid(side):
		var path: NodePath = (side as Machine).get_path()
		(side as Machine).free()
		_tree.set_multiplayer(null, path)


func _flat_navmesh() -> void:
	NavigationStep.setup_map(_world.get_world_3d().navigation_map)
	var nm: NavigationMesh = NavigationStep.new_navmesh()
	nm.vertices = PackedVector3Array([Vector3(-30, 0, -30), Vector3(30, 0, -30), Vector3(30, 0, 30), Vector3(-30, 0, 30)])
	nm.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	_world.add_child(region)


func _until(condition: Callable, seconds: float = 4.0) -> bool:
	return await wait_real(_tree, condition, seconds)


## Temps réel : les messages passent par de vraies sockets.
func _pause(seconds: float) -> void:
	await wait_real(_tree, func() -> bool: return false, seconds)


## Chien créé avant que le monde du client soit prêt : il le reçoit ensuite, avec son état.
func _test_late_join() -> void:
	_dog_h = _host.dogs.spawn_at(Vector3.ZERO, 0.6)
	_dog_h.rename("Rex")
	_bond(_id, &"connu")
	await _pause(0.3)
	check(_client.dogs.first() == null, "chien envoyé à un client dont le monde n'est pas prêt")
	NetPeers.world_ready = PackedInt32Array([_id])
	_host.dogs.send_all_to(_id)
	_host.game.send_all_to(_id)
	check(await _until(func() -> bool: return _client.dogs.first() != null), "arrivée tardive : pas de chien")
	_dog_c = _client.dogs.first()
	if _dog_c == null:
		return
	check(_dog_c.name == _dog_h.name and _dog_c.brain == null and _dog_c.body.remote and not _dog_c.is_physics_processing(), "marionnette avec un cerveau")
	check(await _until(func() -> bool: return _dog_c.dog_name == "Rex" and _dog_c.mind.bonds.level(_id).id == &"connu"), "nom ou palier non reçus")
	_host.dogs.send_all_to(_id)
	await _pause(0.2)
	check(_client.dogs.companions.size() == 1, "chien en double")


## Le cerveau de l'hôte est coupé : le test tient le corps.
func _test_motion() -> void:
	_dog_h.set_physics_process(false)
	_dog_h.brain.interrupt()
	_dog_h.brain._stop()
	await _until(func() -> bool: return _dog_h.body.mover.nav_ready())
	var worst: Array[float] = [0.0]
	var speeds: Array[float] = []
	_dog_h.body.go_to(Vector3(0, 0, -14), &"trot", 0.4)
	# Cadence réelle : à --fixed-fps les images s'enchaînent plus vite que les messages.
	var step: Callable = func() -> bool:
		OS.delay_msec(int(1000.0 * DT))
		worst[0] = maxf(worst[0], _dog_c.global_position.distance_to(_dog_h.global_position))
		if _dog_h.body.speed() > 2.0:
			speeds.append(_dog_c.body.speed())
		return _dog_h.body.arrived() and _dog_c.body.speed() < 0.05
	check(await _until(step, 14.0), "trajet non terminé : hôte %s, client %s" % [_dog_h.global_position, _dog_c.global_position])
	speeds = speeds.slice(speeds.size() / 3)
	print("    marionnette : écart maximal %.2f m, vitesse vue %.1f à %.1f m/s" % [worst[0], speeds.min(), speeds.max()])
	check(worst[0] < 1.0 and _dog_c.global_position.distance_to(_dog_h.global_position) < 0.1, "marionnette à %.2f m" % worst[0])
	check(float(speeds.min()) > 1.2, "allure hachée chez le client : %.1f m/s" % speeds.min())
	var heard: Array[StringName] = []
	_dog_c.body.gestured.connect(func(g: StringName) -> void: heard.append(g))
	_dog_c.body.spoke.connect(func(s: StringName, _n: float) -> void: heard.append(s))
	_dog_h.body.set_mood(&"wag_fast", 0.7, 0.4)
	_dog_h.body.look_at_point(Vector3(3, 1, -14), 1.0)
	_dog_h.body.pose(&"sit")
	_dog_h.body.limping = true
	_dog_h.body.play(&"yawn")
	_dog_h.body.speak(&"bark")
	await _until(func() -> bool: return heard.size() >= 2 and _dog_c.body.animator.get_pose() == &"sit")
	check(heard.has(&"yawn") and heard.count(&"bark") == 1, "gestes et voix chez le client : %s" % [heard])
	var m: CompanionPoseModifier = _dog_c.body.modifier
	check(_dog_c.body.animator.get_pose() == &"sit" and _dog_c.body.limping and m.tail == &"wag_fast" and is_equal_approx(m.ears, 0.7)
			and m.look_weight == 1.0 and m.look_point.is_equal_approx(Vector3(3, 1, -14)), "attitude, humeur ou regard non reçus")
	_dog_h.body.teleport(Vector3(0, 0, 1.4), 0.0)
	_dog_h.body.limping = false
	check(await _until(func() -> bool: return _dog_c.global_position.distance_to(_dog_h.global_position) < 0.05, 1.0), "déplacement d'un coup non suivi")


## MAI-6, PRE-2 : amitié et maître se disent aux joueurs concernés seulement.
func _test_bond() -> void:
	_bond(_id, &"ami")
	_dog_h.mind.masters._set_master(_id)
	check(await _until(func() -> bool: return _dog_c.mind.masters.master == _id and _dog_c.mind.bonds.level(_id).id == &"ami"), "maître ou palier non reçus")
	check(await _until(func() -> bool: return _client.heard("votre ami") and _client.heard("son maître")), "messages au client : %s" % [_client.said])
	check(not _host.heard("Rex"), "messages reçus par l'autre joueur : %s" % [_host.said])
	_bond(1, &"ami")
	_dog_h.mind.masters._set_master(1)
	check(await _until(func() -> bool: return _client.heard("ne vous suit plus") and _host.heard("son maître")), "changement de maître non dit")
	_dog_h.mind.masters._set_master(_id)
	await _until(func() -> bool: return _dog_c.mind.masters.master == _id)
	var care: CompanionCare = _dog_c.get_node(^"Care")
	check(await _until(func() -> bool:
		var s: CareSituation = care.situation(_id)
		return s.name == "Rex" and s.level != null and s.level.id == &"ami"), "invite du client : palier ou nom faux")


## Le client nourrit et parle ; l'hôte décide.
func _test_requests() -> void:
	_place(_id, Vector3(0, 0.02, 2.8))
	_give(_id, &"croquettes")
	_dog_h.mind.needs.add(&"hunger", 1.0)
	var cares: Array[StringName] = []
	_dog_h.cared.connect(func(p: int, e: CareEvent) -> void: cares.append(e.id if p == _id else &"?"))
	(_dog_c.get_node(^"Care") as CompanionCare).net_care(CareRules.FEED)
	check(await _until(func() -> bool: return cares.has(&"feed") or cares.has(&"treat")), "nourri par le client : %s" % [cares])
	check(_host.game.items.inventory_of(_id).get_slot(0) == null, "aliment non consommé")
	_dog_h.mind.rng.seed = 2
	_dog_h.set_physics_process(true)
	var answers: Array[StringName] = []
	_dog_h.order_answered.connect(func(p: int, order: StringName, _ok: bool) -> void: answers.append(order if p == _id else &"?"))
	check(_client.speech.say("Rex, assis", Utterance.TEXT), "parole refusée")
	check(await _until(func() -> bool: return answers == ([&"sit"] as Array[StringName])), "ordre du client : %s" % [answers])
	_dog_h.set_physics_process(false)


## DAN-6, DAN-7.
func _test_wounds() -> void:
	_dog_h.go_down()
	check(await _until(func() -> bool: return _dog_c.is_downed() and _client.heard("gravement blessé") and _host.heard("gravement blessé")), "blessure non reçue")
	_place(_id, _dog_h.global_position + Vector3(0, 0.02, 1.3))
	_give(_id, &"bandage")
	(_dog_c.get_node(^"Care") as CompanionCare)._clock += 5.0
	(_dog_h.get_node(^"Care") as CompanionCare)._clock += 5.0
	(_dog_c.get_node(^"Care") as CompanionCare).net_care(CareRules.HEAL)
	check(await _until(func() -> bool: return not _dog_h.is_downed() and not _dog_c.is_downed() and _dog_c.body.limping), "soigné par le client : toujours à terre")
	check(await _until(func() -> bool: return _host.heard("est sauvé")) and not _client.heard("est sauvé"), "sauvetage mal annoncé")
	_dog_h.mind.saved_peer = _id
	_dog_h.die()
	check(await _until(func() -> bool: return _dog_c.is_dead() and _client.heard("sauvé la vie")), "mort non reçue : %s" % [_client.said])


## Nouveau monde : l'ancien disparaît partout, le nouveau repart de zéro.
func _test_new_world() -> void:
	var old: String = _dog_h.name
	NetPeers.world_ready = PackedInt32Array()
	_host.dogs.clear()
	_client.dogs.clear()
	await _pause(0.1)
	check(not is_instance_valid(_dog_h) and not is_instance_valid(_dog_c), "ancien chien encore là")
	NetPeers.world_ready = PackedInt32Array([_id])
	_dog_h = _host.dogs.spawn_at(Vector3.ZERO, 0.0)
	check(await _until(func() -> bool: return _client.dogs.first() != null), "nouveau chien non reçu")
	_dog_c = _client.dogs.first()
	check(_dog_h.name != old and _dog_c.name == _dog_h.name and _dog_c.dog_name == _dog_h.dog_name and not _dog_c.is_dead(), "nouveau chien différent chez le client")


## Le maître quitte la partie : deuil, sans reproche ; puis fin de partie : tout s'arrête.
func _test_leaving(peer: ENetMultiplayerPeer) -> void:
	_host.game.sync.broadcast(&"run_end", [false, 1])
	check(await _until(func() -> bool: return not _dog_h.can_process() and not _dog_c.can_process()), "partie finie : le chien tourne encore")
	_dog_h.process_mode = Node.PROCESS_MODE_INHERIT
	_bond(_id, &"ami")
	_dog_h.mind.masters._set_master(_id)
	var before: int = _host.said.size()
	_close_machine(_client)
	peer.close()
	NetPeers.world_ready = PackedInt32Array()
	_host.players.get_node(str(_id)).queue_free()
	check(await _until(func() -> bool: return _dog_h.mind.masters.mourned == _id), "départ du maître ignoré")
	check(_host.said.size() == before, "départ : message inutile %s" % [_host.said.slice(before)])
	await _pause(0.3)


func _bond(peer: int, level: StringName) -> void:
	var i: int = _dog_h.def.level_index(level)
	var l: BondLevel = _dog_h.def.levels[i]
	var s: BondState = _dog_h.mind.bonds.state(peer)
	s.affection = l.min_affection + 8.0
	s.trust = l.min_trust + 8.0
	s.familiarity = l.min_familiarity + 8.0
	s.care = 60.0
	_dog_h.mind.bonds.tick(0.0, {})


func _place(peer: int, at: Vector3) -> void:
	for side: Machine in [_host, _client] as Array[Machine]:
		(side.players.get_node(str(peer)) as Node3D).global_position = at


func _give(peer: int, item: StringName) -> void:
	var inv: Inventory = _host.game.items.inventory_of(peer)
	inv.selected = 0
	inv.slots[0] = ItemStack.new(item)
	_host.game.items.inventory_changed(peer)
