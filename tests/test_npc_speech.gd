extends TestCase
## ORD-1, ORD-2, ORD-9 : parole d'un joueur jusqu'aux PNJ. Solo (portées, limites, visée, bruit, saisie
## au clavier, sifflet), puis deux machines reliées en ENet dans ce processus (hôte autoritaire).

const PLAYER := preload("res://player/player.tscn")
const SET: OrderSet = preload("res://companions/dog/orders/dog_orders.tres")
const PORT: int = 24817


## Monstre factice qui note ce qu'il entend.
class Ear extends Node3D:
	var heard: int = 0
	func apply_hit() -> void: pass
	func alert_to(_at: Vector3, _strength: float) -> void: heard += 1


## Paroles reçues par un PNJ factice.
class Npc extends Node3D:
	var listener := NpcListener.new()
	var said: Array[Utterance] = []
	var orders: Array[Order] = []
	func _init() -> void:
		listener.names = PackedStringArray(["Rex"])
		listener.order_set = SET
		listener.heard.connect(func(u: Utterance, o: Array[Order]) -> void:
			said.append(u)
			orders = o)
		add_child(listener)


func run(tree: SceneTree) -> void:
	_test_limiter()
	_test_loud()
	check(WhistleSound.stream().data.size() > 10000 and WhistleSound.stream().get_length() < 1.5, "sifflet : son vide ou trop long")
	check(_key(&"speak", KEY_ENTER) and _key(&"whistle", KEY_B), "touches Entrée ou B non déclarées")
	await _test_solo(tree)
	await _test_input(tree)
	await _test_network(tree)


func _key(action: StringName, key: Key) -> bool:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	if not InputMap.has_action(action) or not InputMap.event_is_action(e, action):
		return false
	for other: StringName in InputMap.get_actions():
		if other != action and not String(other).begins_with("ui_") and InputMap.event_is_action(e, other):
			return false
	return true


## Le « ! » d'une phrase dictée vient de la reconnaissance vocale : seul le texte tapé peut être fort.
func _test_loud() -> void:
	check(Utterance.create("Rex, viens !", Utterance.TEXT).loud and Utterance.create("REX VIENS", Utterance.TEXT).loud, "texte crié : pas fort")
	check(not Utterance.create("Rex, viens !", Utterance.VOICE).loud, "voix : « ! » pris pour un cri")


func _test_limiter() -> void:
	var t := SpeechTuning.new()
	var l := SpeechLimiter.new(t)
	var ok: int = 0
	for i: int in 50:
		ok += int(l.accept(7, Utterance.TEXT, 10.0))
	check(ok == t.burst, "rafale : %d phrases acceptées" % ok)
	check(l.accept(8, Utterance.TEXT, 10.0), "un bavard prive les autres de parole")
	check(l.accept(7, Utterance.TEXT, 10.0 + t.refill_seconds * 1.1), "la parole ne revient pas")
	check(l.accept(7, Utterance.WHISTLE, 20.0) and not l.accept(7, Utterance.WHISTLE, 20.1), "sifflet non limité")
	# Paquets qui se rattrapent : ce que le joueur a eu le droit d'émettre, l'hôte l'accepte.
	var host := SpeechLimiter.new(t, true)
	check(host.accept(7, Utterance.WHISTLE, 10.08) and host.accept(7, Utterance.WHISTLE, 10.0 + t.whistle_interval + 0.03), "sifflet permis au client, refusé par l'hôte")
	ok = 0
	for i: int in 50:
		ok += int(host.accept(7, Utterance.TEXT, 10.0))
	check(ok == t.burst + t.host_extra_burst, "hôte, rafale : %d phrases acceptées" % ok)


## Note ce qui atteint le jeu.
class Leak extends Node:
	var got := PackedStringArray()
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.is_pressed():
			got.append(event.as_text())


## Saisie ouverte en marchant aux flèches ; rien de ce qu'on tape n'atteint le jeu.
func _test_typing(tree: SceneTree, bus: SpeechBus) -> void:
	var line: SpeechLine = bus.input.line
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_UP
	arrow.physical_keycode = KEY_UP
	arrow.pressed = true
	Input.parse_input_event(arrow)
	Input.flush_buffered_events()
	await tree.process_frame
	check(Input.is_action_pressed(&"ui_up"), "flèche non tenue")
	await _press(tree, KEY_ENTER)
	var leak := Leak.new()
	tree.root.add_child(leak)
	await _press(tree, KEY_G, "g".unicode_at(0))
	check(line.edit.text == "g", "flèche tenue : on ne peut pas écrire (« %s »)" % line.edit.text)
	var ctrl_g := InputEventKey.new()
	ctrl_g.keycode = KEY_G
	ctrl_g.physical_keycode = KEY_G
	ctrl_g.ctrl_pressed = true
	ctrl_g.pressed = true
	tree.root.push_input(ctrl_g)
	await _press(tree, KEY_F6)
	check(leak.got.is_empty(), "touches passées au jeu pendant la saisie : %s" % [leak.got])
	await _press(tree, KEY_ESCAPE)
	leak.free()
	arrow = arrow.duplicate()
	arrow.pressed = false
	Input.parse_input_event(arrow)
	Input.flush_buffered_events()
	await tree.process_frame


## Scène de partie réduite : { root, players, bus } ; un mur devant le joueur.
func _scene(tree: SceneTree, title: String, peers: Array[int]) -> SpeechBus:
	var root := Node3D.new()
	root.name = title
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	tree.root.add_child(root)
	for id: int in peers:
		_add_player(players, id)
	var wall := StaticBody3D.new()
	wall.name = "Mur"
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	(col.shape as BoxShape3D).size = Vector3(20, 6, 1)
	wall.add_child(col)
	wall.position = Vector3(0, 0, -10)
	root.add_child(wall)
	var bus := SpeechBus.new()  # Seul nœud à ajouter : il trouve « Players » lui-même.
	root.add_child(bus)
	return bus


func _add_player(players: Node, id: int) -> void:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	players.add_child(p)
	p.set_physics_process(false)


func _npc(parent: Node, at: Vector3) -> Npc:
	var n := Npc.new()
	parent.add_child(n)
	n.global_position = at
	return n


func _test_solo(tree: SceneTree) -> void:
	var bus: SpeechBus = _scene(tree, "ParoleSolo", [1])
	bus.tuning = bus.tuning.duplicate()
	bus._limiter = SpeechLimiter.new(bus.tuning)
	bus._local_limiter = SpeechLimiter.new(bus.tuning)
	bus.tuning.burst = 100
	bus.tuning.whistle_interval = 0.0
	var root: Node = bus.get_parent()
	var near: Npc = _npc(root, Vector3(5, 0, 0))
	var mid: Npc = _npc(root, Vector3(22, 0, 0))
	var far: Npc = _npc(root, Vector3(70, 0, 0))
	var ear := Ear.new()
	ear.add_to_group(MonsterHit.GROUP)
	root.add_child(ear)
	ear.global_position = Vector3(0, 0, 30)
	await physics_frames(tree, 2)

	check(bus.say("Rex, va là-bas", Utterance.VOICE), "phrase refusée")
	check(near.said.size() == 1 and mid.said.is_empty() and far.said.is_empty(), "portée de la voix (ORD-9)")
	var u: Utterance = near.said[0]
	check(u.peer == 1 and u.speaker == bus.speaker_of(1) and u.kind == Utterance.VOICE and u.clean == "rex va la bas", "Utterance incomplète")
	check(u.has_aim() and absf(u.aim_point.z + 9.5) < 0.1, "point visé faux : %s" % u.aim_point)
	check(tree.root.get_node_or_null(u.aim_node_path) == root.get_node("Mur"), "corps visé faux : %s" % u.aim_node_path)
	check(near.orders[0].id == &"go_there" and near.orders[0].target_point == u.aim_point, "ordre ou cible faux")
	bus.say("Rex viens ici !", Utterance.TEXT)
	check(near.said.size() == 2 and mid.said.size() == 1 and far.said.is_empty(), "la voix forte ne porte pas plus loin")
	check(ear.heard == 0, "une voix forte s'entend de trop loin")
	bus.say("", Utterance.WHISTLE)
	check(far.said.size() == 1 and far.orders.size() == 1 and far.orders[0].id == &"come", "sifflet : portée ou rappel")
	check(ear.heard == 1, "les monstres n'entendent pas le sifflet (ORD-9)")
	near.listener.enabled = false
	bus.say("Rex assis", Utterance.TEXT)
	check(near.said.size() == 3, "un PNJ sourd a entendu")

	# Demandes malveillantes ou fausses, telles qu'un client pourrait les envoyer.
	check(bus._receive(1, "assis", &"radio", Vector3.INF, "") == null, "genre inconnu accepté")
	check(bus._receive(9, "assis", Utterance.TEXT, Vector3.INF, "") == null, "pair sans joueur accepté")
	check(bus._receive(1, " ?! ", Utterance.TEXT, Vector3.INF, "") == null, "phrase vide acceptée")
	check(bus._receive(1, "a b ".repeat(5000), Utterance.TEXT, Vector3.INF, "").text.length() <= bus.tuning.max_chars, "phrase non bornée")
	check(not bus._receive(1, "va là", Utterance.TEXT, Vector3(900, 0, 0), "Mur").has_aim(), "point visé trop loin accepté")
	check(not bus._receive(1, "va là", Utterance.TEXT, Vector3(NAN, 0, 0), "Mur").has_aim(), "point visé non fini accepté")
	for path: String in ["../..", "/root", "Players/../..", "Absent", "Mur:position"]:
		check(bus._receive(1, "va là", Utterance.TEXT, Vector3.ZERO, path).aim_node_path.is_empty(), "chemin %s accepté" % path)
	bus.speaker_of(1).remove_from_group(&"player")
	check(not bus.say("Rex viens", Utterance.TEXT), "un mort parle")
	root.queue_free()
	await tree.process_frame


func _press(tree: SceneTree, key: Key, unicode: int = 0) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.unicode = unicode if down else 0
		e.pressed = down
		tree.root.push_input(e)
	await tree.process_frame


func _test_input(tree: SceneTree) -> void:
	var bus: SpeechBus = _scene(tree, "ParoleClavier", [1])
	var pause: Node = (load("res://menu/pause_menu.tscn") as PackedScene).instantiate()
	bus.get_parent().add_child(pause)
	var npc: Npc = _npc(bus.get_parent(), Vector3(3, 0, 0))
	await physics_frames(tree, 2)
	check(tree.root.get_node_or_null(^"VoiceTextListener") == null, "VoiceText créé en headless")
	var line: SpeechLine = bus.input.line
	var player: Node3D = bus.speaker_of(1)
	await _press(tree, KEY_ENTER)
	check(line.is_open() and player.get(&"input_enabled") == false, "Entrée n'ouvre pas la saisie ou laisse le joueur agir")
	await _press(tree, KEY_B, "b".unicode_at(0))
	check(line.edit.text == "b" and npc.said.is_empty(), "taper un « b » siffle ou n'écrit pas")
	await _press(tree, KEY_ESCAPE)
	check(not line.is_open() and player.get(&"input_enabled") == true and npc.said.is_empty(), "Échap n'annule pas")
	check(not bool(pause.call(&"is_open")), "Échap ouvre aussi la pause")
	await _press(tree, KEY_ENTER)
	check(line.edit.text == "", "l'ancienne phrase est restée")
	line.edit.text = "Rex assis"
	await _press(tree, KEY_ENTER)
	check(not line.is_open() and npc.said.size() == 1 and npc.orders[0].id == &"sit", "phrase tapée non dite")
	check(line.echo.visible and line.echo.text.contains("Rex assis"), "phrase tapée non rappelée")
	line.echo.visible = false
	bus.input._on_phrase_said("Rex couché")
	check(npc.said.size() == 2 and npc.said[1].kind == Utterance.VOICE and not line.echo.visible, "phrase au micro : non dite, ou affichée")
	await _press(tree, KEY_B, "b".unicode_at(0))
	check(npc.said.size() == 3 and npc.said[2].kind == Utterance.WHISTLE, "B ne siffle pas")
	check(not player.find_children("*", "AudioStreamPlayer3D", false, false).filter(
		func(a: AudioStreamPlayer3D) -> bool: return a.stream == WhistleSound.stream()).is_empty(), "sifflet inaudible")
	await _test_typing(tree, bus)
	# Mort pendant la saisie : elle se ferme sans rendre les commandes.
	await _press(tree, KEY_ENTER)
	player.remove_from_group(&"player")
	await tree.process_frame
	await tree.process_frame
	check(not line.is_open() and player.get(&"input_enabled") == false, "un mort garde la saisie ou reprend les commandes")
	await _press(tree, KEY_ENTER)
	check(not line.is_open(), "un mort ouvre la saisie")
	bus.get_parent().queue_free()
	await tree.process_frame


func _test_network(tree: SceneTree) -> void:
	var host_api := SceneMultiplayer.new()
	var client_api := SceneMultiplayer.new()
	tree.set_multiplayer(host_api, ^"/root/ParoleHote")
	tree.set_multiplayer(client_api, ^"/root/ParoleClient")
	var server := ENetMultiplayerPeer.new()
	var client := ENetMultiplayerPeer.new()
	check(server.create_server(PORT) == OK and client.create_client("127.0.0.1", PORT) == OK, "ENet local indisponible")
	host_api.multiplayer_peer = server
	client_api.multiplayer_peer = client
	var id: int = client.get_unique_id()
	var host: SpeechBus = _scene(tree, "ParoleHote", [1, id])
	var remote: SpeechBus = _scene(tree, "ParoleClient", [1, id])
	var linked: bool = await wait_real(tree, func() -> bool: return host_api.get_peers().has(id) and client_api.get_peers().has(1), 5.0)
	check(linked, "client non relié")
	var loaded: PackedInt32Array = NetPeers.loaded
	NetPeers.loaded = PackedInt32Array([id])
	var npc: Npc = _npc(host.get_parent(), Vector3(4, 0, 0))
	var npc_far: Npc = _npc(host.get_parent(), Vector3(60, 0, 0))
	npc_far.listener.hearing = 0.0
	# La machine du client n'interprète rien : l'hôte seul décide.
	var decided: Array[Utterance] = []
	remote.spoken.connect(func(u: Utterance) -> void: decided.append(u))
	var whistles: Array[int] = []
	host.whistled.connect(func(p: int, _at: Vector3) -> void: whistles.append(p))
	remote.whistled.connect(func(p: int, _at: Vector3) -> void: whistles.append(p * 10))
	if linked:
		remote.say("Rex, assis", Utterance.TEXT)
		check(await wait_real(tree, func() -> bool: return npc.said.size() == 1, 3.0), "phrase du client perdue")
		check(npc.said.size() == 1 and npc.said[0].peer == id and npc.orders[0].id == &"sit", "phrase du client mal attribuée")
		await _test_privacy(tree, remote, npc)
		remote.say("", Utterance.WHISTLE)
		check(await wait_real(tree, func() -> bool: return whistles.size() == 2, 3.0), "sifflet du client non entendu chez l'hôte")
		host.say("", Utterance.WHISTLE)
		check(await wait_real(tree, func() -> bool: return whistles.size() == 4, 3.0), "sifflet de l'hôte non entendu chez le client")
		await wait_real(tree, func() -> bool: return false, 0.1)
		check(whistles == ([id * 10, id, 1, 10] as Array[int]), "sifflets joués : %s" % [whistles])
		# Client modifié qui contourne sa propre limite.
		var before: int = npc.said.size()
		for i: int in 40:
			remote._rpc_say.rpc_id(1, "Rex viens", Utterance.TEXT, Vector3.INF, "")
		await wait_real(tree, func() -> bool: return false, 0.3)
		check(npc.said.size() > before and npc.said.size() - before <= host.tuning.burst + host.tuning.host_extra_burst + 1, "inondation : %d phrases passées" % (npc.said.size() - before))
		check(decided.is_empty() and npc_far.said.is_empty(), "parole entendue hors de l'hôte ou hors de portée")
	NetPeers.loaded = loaded
	host.get_parent().queue_free()
	remote.get_parent().queue_free()
	await tree.process_frame
	client.close()
	server.close()
	tree.set_multiplayer(null, ^"/root/ParoleHote")
	tree.set_multiplayer(null, ^"/root/ParoleClient")


## Écoute permanente, micro fermé aux autres : seule une phrase qui nomme un PNJ proche quitte la machine du client.
func _test_privacy(tree: SceneTree, remote: SpeechBus, npc: Npc) -> void:
	var mode: Settings.MicMode = Settings.mic_mode
	Settings.mic_mode = Settings.MicMode.PUSH_TO_TALK
	var ears: Npc = _npc(remote.get_parent(), Vector3(4, 0, 0))  # Sa marionnette chez le client.
	var input: SpeechInput = remote.input
	var before: int = npc.said.size()
	input._open_ms = -100000
	input._on_phrase_said("je te rappelle ce soir")
	await wait_real(tree, func() -> bool: return false, 0.3)
	check(npc.said.size() == before, "phrase privée envoyée à l'hôte")
	input._on_phrase_said("Rex couché")
	check(await wait_real(tree, func() -> bool: return npc.said.size() == before + 1, 3.0), "phrase au chien retenue")
	input._on_text(1, "on", false, 0)
	input._open_ms = Time.get_ticks_msec()  # V tenue pendant qu'il parle.
	input._on_phrase_said("on y va")
	check(await wait_real(tree, func() -> bool: return npc.said.size() == before + 2, 3.0), "phrase dite à tous retenue")
	Settings.mic_mode = mode
	ears.free()
	await wait_real(tree, func() -> bool: return false, 1.7)  # La réserve de phrases se remplit.
