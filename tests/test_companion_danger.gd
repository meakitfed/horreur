extends "res://tests/companion_brain_case.gd"
## Danger et sacrifice : DAN-1 à DAN-8 côté hôte, et saisie interrompue chez une victime distante (deux machines
## reliées en ENet dans ce processus).

const PORT: int = 24831


func run(tree: SceneTree) -> void:
	await _open_brain(tree)
	await _test_alert()
	await _test_voice()
	await _test_nerves()
	await _test_order_under_threat()
	_test_chance()
	await _test_sacrifice(true)
	await _test_sacrifice(false)
	await _test_no_sacrifice()
	await _test_downed()
	await _test_divert()
	await _test_protected()
	await _close()
	await _test_remote_release(tree)


func _beast(at: Vector3) -> Beast:
	var b := Beast.new()
	_world.add_child(b)
	b.global_position = at
	return b


## Un vrai Monster immobile, cerveau arrêté : le test pose son état.
func _monster(at: Vector3) -> Monster:
	var m: Monster = MONSTER.instantiate() as Monster
	_world.add_child(m)
	m.global_position = at
	m.set_physics_process(false)
	m.perception.set_physics_process(false)
	return m


## DAN-1 : senti sans ligne de vue, alerte par degrés, le corps pointe la menace.
func _test_alert() -> void:
	await _new_dog(5)
	await _run(1.0)
	var wall: StaticBody3D = _box(Vector3(0.3, 4, 12), Transform3D(Basis.IDENTITY, Vector3(22, 2, 0)))
	var b: Beast = _beast(Vector3(27, 0, 0))
	var said: Array[StringName] = []
	_body.spoke.connect(func(s: StringName, _n: float) -> void: said.append(s))
	check(await _run(1.0, _doing([&"alert"])), "menace à 27 m non sentie : %s" % dog.activity())
	await _run(1.2)
	var facing: float = rad_to_deg((-dog.global_basis.z).angle_to(b.global_position - dog.global_position))
	check(facing < 20.0, "ne pointe pas la menace : %.0f°" % facing)
	check(dog.mind.threats.level() == 1 and said.is_empty(), "premier degré bruyant : %s" % [said])
	check(_body.modifier.ears > 0.5 and _body.modifier.look_weight == 1.0, "oreilles ou regard ailleurs")
	b.global_position = Vector3(17, 0, 0)
	await _run(3.0)
	check(dog.mind.threats.level() == 2 and said.has(&"growl") and not said.has(&"bark"), "deuxième degré : %s" % [said])
	b.global_position = dog.global_position + Vector3(6, 0, 0)
	b.noises = 0
	_trait(&"vocal", 0.85)
	await _run(4.0)
	check(said.has(&"bark"), "troisième degré muet : %s" % [said])
	check(b.noises > 0, "le monstre n'entend pas l'aboiement (DAN-3)")
	b.free()
	wall.free()
	await _run(0.6)
	check(dog.mind.threats.level() == 0, "menace disparue encore sentie")


## DAN-2 : près de son maître il grogne plutôt ; « chut » le fait taire et lui coûte.
func _test_voice() -> void:
	var barks: Array[int] = [0, 0, 0]
	for round_index: int in 3:
		await _new_dog(9)
		_trait(&"courage", 0.9)
		var p: Node3D = _player(2, Vector3(0, 0, 2))
		if round_index > 0:
			_make_master(2)
		else:
			_bond(2, &"connu")
		dog.mind.silent = 100.0 if round_index == 2 else 0.0
		dog.mind.needs.add(&"fear", -1.0)
		var m: Beast = _beast(Vector3(0, 0, -7))
		_body.spoke.connect(func(s: StringName, _n: float) -> void: barks[round_index] += int(s == &"bark" or (round_index == 2 and s != &"whine")))
		var end: float = 45.0 if round_index < 2 else 8.0
		await _run(end, func() -> bool:
			m.global_position = dog.global_position + Vector3(0, 0, -7)
			p.global_position = dog.global_position + Vector3(0, 0, 2)
			return false)
		if round_index == 2:
			check(dog.mind.needs.get_need(&"fear") > 0.1, "se taire ne lui coûte rien")
		m.free()
		_clear_players()
	check(barks[1] * 3 <= barks[0] * 2 and barks[0] > 3, "près du maître, aboie autant : %s" % [barks])
	check(barks[2] == 0, "« chut » : encore de la voix")


## DAN-4 : la même menace, selon le courage et l'entourage.
func _test_nerves() -> void:
	var done: Dictionary[String, StringName] = {}
	var faced: float = 0.0
	for bold: bool in [false, true] as Array[bool]:
		for with_master: bool in [false, true] as Array[bool]:
			await _new_dog(13)
			_trait(&"courage", 0.95 if bold else 0.2)
			if with_master:
				_player(2, Vector3(3, 0, 0))
				_make_master(2)
			var m: Beast = _beast(Vector3(0, 0, -6))
			var tally: Dictionary[StringName, int] = {}
			await _run(7.0, func() -> bool:
				tally[dog.activity()] = tally.get(dog.activity(), 0) + 1
				return false)
			if bold and not with_master:
				faced = tally.get(&"alert", 0) * DT / 7.0
			var best: StringName = &""
			for id: StringName in tally:
				if id != &"alert" and tally[id] > tally.get(best, 0):
					best = id
			done["%s%s" % ["brave" if bold else "peureux", " + maître" if with_master else ""]] = best
			m.free()
			_clear_players()
	print("    devant un monstre : %s" % [done])
	check(done["peureux"] == &"flee", "peureux et seul, ne fuit pas : %s" % done["peureux"])
	check(done["peureux + maître"] == &"hide_behind", "peureux, ne se cache pas : %s" % done["peureux + maître"])
	check(done["brave + maître"] == &"interpose", "brave, ne s'interpose pas : %s" % done["brave + maître"])
	check(done["brave"] != &"flee", "brave, fuit")
	check(faced > 0.5, "brave et seul, ignore le monstre : %.2f" % faced)


## Un ordre tient selon le courage et la confiance.
func _test_order_under_threat() -> void:
	var held: Array[bool] = []
	for bold: bool in [false, true] as Array[bool]:
		await _new_dog(17)
		_trait(&"courage", 0.9 if bold else 0.15)
		var p: Node3D = _player(2, Vector3(0, 0, 9))
		_make_master(2, &"intime" if bold else &"ami")
		_say("Rex assis", p)
		await _run(1.5)
		var m: Beast = _beast(Vector3(0, 0, -11))
		await _run(1.0)
		m.global_position = Vector3(0, 0, -8.9)
		await _run(3.0)
		held.append(dog.activity() == &"hold_pose")
		m.free()
		_clear_players()
	check(held == ([false, true] as Array[bool]), "assis devant le danger (peureux, brave) : %s" % [held])


## DAN-8 : jamais sous le palier ami ; monte avec l'affection ; certain pour un maître intime.
func _test_chance() -> void:
	var p: Node3D = _player(2, Vector3(0, 0, 3))
	var s: Behaviour = dog.brain.find(&"sacrifice")
	_trait(&"courage", 0.5)
	for level: StringName in [&"hostile", &"inconnu", &"connu"] as Array[StringName]:
		_bond(2, level)
		check(float(s.call(&"chance", p)) == 0.0, "se sacrifie pour un %s" % level)
	_bond(2, &"ami", 40.0)
	var low: float = s.call(&"chance", p)
	_bond(2, &"ami", 90.0)
	var high: float = s.call(&"chance", p)
	check(low > 0.2 and high > low + 0.2, "l'affection ne compte pas : %.2f, %.2f" % [low, high])
	_make_master(2, &"intime")
	check(float(s.call(&"chance", p)) == 1.0, "maître intime : pas certain")
	_clear_players()


## DAN-5 : grabbed : le maître est déjà saisi ; sinon, il va l'être (monstre en chasse, tout près).
func _test_sacrifice(grabbed: bool) -> void:
	await _new_dog(19)
	var p: Node3D = _player(2, Vector3(0, 0, -8))
	_make_master(2)
	var m: Monster = _monster(Vector3(0, 0, -9.5 if grabbed else -12.0))
	await _run(0.5)
	check(dog.activity() != &"sacrifice", "se jette sans raison")
	var saved: Array[int] = []
	dog.sacrificed.connect(func(peer: int, _m: Node3D) -> void: saved.append(peer))
	m._bind_player(p)
	m.change_state(Monster.ATTACK if grabbed else Monster.CHASE)
	m.set_physics_process(false)
	check(m.attack.active == grabbed, "saisie de test")
	var done: bool = await _run(4.0, func() -> bool: return dog.is_downed())
	check(done, "%s : ne se jette pas (%s)" % ["saisie" if grabbed else "chasse", dog.activity()])
	check(not m.attack.active and m.state == Monster.HIT, "monstre non arrêté : %s" % m.state)
	check(m.last_hit != null and m.last_hit.stun >= DEF.tuning.sacrifice_stun and m.last_hit.flee > 5.0, "ni étourdi ni en fuite")
	check(saved == ([2] as Array[int]) and dog.mind.saved_peer == 2, "sauvé : %s" % [saved])
	await _run(1.0)
	check(dog.activity() == &"downed", "debout après le sacrifice : %s" % dog.activity())
	m.free()
	_clear_players()


## Un inconnu saisi n'est pas sauvé ; et un seul tirage par poursuite.
func _test_no_sacrifice() -> void:
	await _new_dog(23)
	_trait(&"courage", 0.9)
	var p: Node3D = _player(2, Vector3(0, 0, -6))
	_bond(2, &"connu")
	var m: Monster = _monster(Vector3(0, 0, -7.5))
	m._bind_player(p)
	m.change_state(Monster.ATTACK)
	check(not await _run(3.0, func() -> bool: return dog.is_downed() or dog.activity() == &"sacrifice"), "se sacrifie pour un joueur à peine connu")
	_bond(2, &"ami", 41.0)
	_trait(&"courage", 0.3)
	var t: Threat = dog.mind.threats.all()[0]
	t.drawn = true  # Tirage déjà fait, et perdu.
	t.accepted = false
	m.attack.active = true
	t.grabbing = true
	t.chasing = true
	var s: Behaviour = dog.brain.find(&"sacrifice")
	for i: int in 50:
		check(s.score() == 0.0, "retire au sort à chaque instant")
	m.free()
	_clear_players()


## DAN-6, DAN-7 : à terre, soigné ou mort ; le corps reste.
func _test_downed() -> void:
	await _new_dog(29)
	var p: Node3D = _player(2, Vector3(0, 0, 3))
	_make_master(2)
	var cries: Array[StringName] = []
	_body.spoke.connect(func(s: StringName, _n: float) -> void: cries.append(s))
	dog.hurt(500.0, null)
	check(dog.is_downed() and not dog.is_dead(), "coup fatal : pas à terre")
	await _run(12.0)
	check(cries.has(&"whine") and dog.activity() == &"downed" and _flat(Vector3.ZERO) < 1.0, "à terre : %s %s" % [dog.activity(), cries])
	dog.revive(2)
	check(not dog.is_downed() and _body.limping, "soigné : ne boite pas")
	await _run(3.0)
	check(_body.animator.level() < 3, "soigné, reste étendu")
	dog.mind.limp = 0.1
	await _run(0.6)
	check(not _body.limping, "boite pour toujours")
	dog.go_down()
	var ends: Array[int] = []
	dog.died.connect(func() -> void: ends.append(1))
	dog.mind.downed = 0.5
	await _run(2.0)
	check(dog.is_dead() and ends.size() == 1 and dog.activity() == &"dead", "ne meurt pas sans soin")
	check(dog.apply_care(2, &"pet") == null, "mort, il reçoit encore des caresses")
	dog.revive(2)
	dog.hurt(10.0, p)
	_say("Rex viens", p, false)
	await _run(1.0)
	check(dog.is_dead() and dog.activity() == &"dead" and _body.animator.level() == 3 and is_instance_valid(dog), "la mort n'est pas définitive")
	_clear_players()


## DAN-4 : diversion quand un monstre chasse celui qu'il aime, d'assez loin pour ne pas devoir se sacrifier.
func _test_divert() -> void:
	await _new_dog(37)
	_trait(&"courage", 0.95)
	var p: Node3D = _player(2, Vector3(0, 0, 12))
	_make_master(2)
	var m: Monster = _monster(Vector3(0, 0, -6))
	m._bind_player(p)
	m.change_state(Monster.CHASE)
	check(await _run(8.0, func() -> bool: return m.last_hit != null), "aucune diversion : %s" % dog.activity())
	check(m.last_hit != null and m.last_hit.stun < 1.5, "diversion aussi forte qu'un sacrifice")
	m.free()
	_clear_players()


## Frapper le monstre qui le menace compte comme protection.
func _test_protected() -> void:
	await _new_dog(43)
	var p: Node3D = _player(2, Vector3(0, 0, 2))
	_bond(2, &"connu")
	var m: Monster = _monster(Vector3(0, 0, -5))
	await _run(0.5)
	var cares: Array[StringName] = []
	dog.cared.connect(func(_peer: int, e: CareEvent) -> void: cares.append(e.id))
	var hit := MonsterHit.create(p.global_position, Vector3.FORWARD, 1.0, 2.0, 0.0)
	hit.attacker = p
	m.apply_hit(hit)
	m.set_physics_process(false)
	await _run(0.6)
	check(cares.has(&"protected"), "protégé : rien ressenti")
	m.free()
	_clear_players()


# --------------------------------------------------------------------------- victime distante

func _side(tree: SceneTree, side_name: String, api: SceneMultiplayer, victim_id: int) -> Monster:
	tree.set_multiplayer(api, NodePath("/root/" + side_name))
	var root := Node3D.new()
	root.name = side_name
	tree.root.add_child(root)
	var me := Node3D.new()
	me.name = "Victime"
	me.add_to_group(&"player")
	me.set_script(preload("res://tests/companion_victim.gd"))
	me.set_multiplayer_authority(victim_id)
	root.add_child(me)
	var m: Monster = MONSTER.instantiate() as Monster
	m.name = "Monstre"
	m.player = me
	root.add_child(m)
	m.global_position = Vector3(0, 0, -2)
	m.perception.set_physics_process(false)
	return m


## La saisie se joue chez la victime ; interrompue chez l'hôte, elle doit s'arrêter là-bas aussi.
func _test_remote_release(tree: SceneTree) -> void:
	var host_api := SceneMultiplayer.new()
	var client_api := SceneMultiplayer.new()
	var server := ENetMultiplayerPeer.new()
	var client := ENetMultiplayerPeer.new()
	check(server.create_server(PORT) == OK and client.create_client("127.0.0.1", PORT) == OK, "ENet local indisponible")
	host_api.multiplayer_peer = server
	client_api.multiplayer_peer = client
	var id: int = client.get_unique_id()
	var host: Monster = _side(tree, "SaisieHote", host_api, id)
	var puppet: Monster = _side(tree, "SaisieClient", client_api, id)
	var linked: bool = await wait_real(tree, func() -> bool: return host_api.get_peers().has(id) and client_api.get_peers().has(1), 5.0)
	check(linked and puppet.is_puppet() and not host.is_puppet(), "client non relié")
	var ready_before: PackedInt32Array = NetPeers.world_ready
	NetPeers.world_ready = PackedInt32Array([id])
	# Chacun ne voit que ses joueurs (les deux scènes partagent l'arbre).
	host._local_player = host.player
	puppet._local_player = puppet.player
	puppet.attack.auto_release = false  # Seul le message de l'hôte peut la finir.
	host.change_state(Monster.ATTACK)
	check(await wait_real(tree, func() -> bool: return puppet.attack.active, 3.0), "la victime distante n'est pas saisie chez elle")
	check(puppet.player.get(&"frozen") == true, "victime non figée")
	host.attack.release()
	check(host.apply_hit(MonsterHit.create(Vector3.ZERO, Vector3.FORWARD, 1.0, 3.0, 0.0)), "coup refusé après le lâcher")
	check(await wait_real(tree, func() -> bool: return not puppet.attack.active, 3.0), "saisie interrompue : la victime distante reste prise")
	check(puppet.player.get(&"frozen") == false, "victime distante encore figée")
	NetPeers.world_ready = ready_before
	for side: String in ["SaisieHote", "SaisieClient"]:
		tree.root.get_node(side).free()
	await tree.process_frame
	client.close()
	server.close()
	tree.set_multiplayer(null, ^"/root/SaisieHote")
	tree.set_multiplayer(null, ^"/root/SaisieClient")
