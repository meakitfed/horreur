extends SceneTree
## Client lancé par test_net_e2e.gd (second processus) : rejoint l'hôte ENet local, attend la partie,
## vérifie ce qu'il reçoit (dont le personnage de l'hôte et le chien), choisit le personnage 2, puis ouvre la
## porte fermée choisie par l'hôte (NetTestUtil.DOOR_FILE ; l'hôte vérifie qu'elle s'ouvre chez lui).
## Code de sortie : 0 si tout va bien, 1 si une vérification échoue, 2 si un délai est dépassé.

const LOG: String = "user://net_client.log"

var _failures: Array[String] = []
var _log: FileAccess
## Plus longue image (ms) : un fil principal bloqué trop longtemps fait tomber la connexion ENet.
var _worst_frame_ms: int = 0
var _last_frame: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		_say("ÉCHEC : " + msg)


## Journal lu par l'hôte (la sortie de ce processus n'est pas visible).
func _say(text: String) -> void:
	print("CLIENT : " + text)
	if _log == null:
		_log = FileAccess.open(LOG, FileAccess.WRITE)
	_log.store_line(text)
	_log.flush()


func _measure_frame() -> void:
	var now: int = Time.get_ticks_msec()
	if _last_frame > 0 and now - _last_frame > _worst_frame_ms:
		_worst_frame_ms = now - _last_frame
		if _worst_frame_ms > 2000:
			_say("image de %d ms" % _worst_frame_ms)
	_last_frame = now


func _run() -> void:
	var net: Node = root.get_node("Net")
	VanIntro.mission_enabled = false  # Comme run_all : pas d'attente du message radio.
	_say("connexion")
	process_frame.connect(_measure_frame)
	root.multiplayer.server_disconnected.connect(func() -> void:
		_say("déconnecté par l'hôte (pire image : %d ms)" % _worst_frame_ms))
	root.get_node("CharacterSync").call(&"choose", 2)
	net.call(&"join_enet", "127.0.0.1")
	var in_game: bool = await NetTestUtil.wait_until(self, func() -> bool:
		return current_scene != null and current_scene.name == &"Main", 60.0)
	if not in_game:
		_say("partie jamais lancée")
		quit(2)
		return
	var main: Node = current_scene
	var world: World = main.get_node("World")
	var ready: bool = await NetTestUtil.wait_until(self, func() -> bool:
		return world.ctx != null and not world.busy and world.ctx.world_seed == int(main.get(&"world_seed")), 180.0)
	if not ready:
		_say("monde jamais généré")
		quit(2)
		return
	_say("monde %d prêt" % world.ctx.world_seed)
	var out_of_van: bool = await NetTestUtil.wait_until(self, func() -> bool: return not bool(main.call(&"in_van")), 30.0)
	_check(out_of_van, "le client ne descend pas de la camionnette (départ de l'hôte jamais reçu)")
	# L'hôte descend en même temps : on lui laisse le temps de charger le détail des maisons proches
	# (une interaction sur un détail qu'il n'a pas encore est ignorée chez lui).
	await NetTestUtil.wait_until(self, func() -> bool: return false, 3.0)
	var players: Node = main.get_node("Players")
	_check(players.get_child_count() == 2, "%d joueurs au lieu de 2" % players.get_child_count())
	var host_player: Node3D = players.get_node_or_null("1") as Node3D
	_check(host_player != null and not bool(host_player.call(&"is_local_player")), "joueur de l'hôte absent ou local")
	var local: Node3D = main.get(&"local_player")
	_check(local != null and local.name == str(root.multiplayer.get_unique_id()), "joueur local mal nommé")
	# L'hôte envoie sa position : le joueur 1 quitte sa cachette (-500).
	var moved: bool = await NetTestUtil.wait_until(self, func() -> bool:
		return host_player != null and host_player.global_position.y > -400.0, 20.0)
	_check(moved, "position du joueur de l'hôte jamais reçue")
	if host_player != null:
		var avatar: PlayerAvatar = host_player.get_node("Avatar")
		var chosen: bool = await NetTestUtil.wait_until(self, func() -> bool: return avatar.index == 1, 10.0)
		_check(chosen, "personnage de l'hôte non reçu (%d au lieu de 1)" % avatar.index)
	_say("joueurs vérifiés")
	# Monstres : marionnettes pilotées par l'hôte.
	if not world.ctx.monsters.is_empty():
		var m: Monster = world.ctx.monsters[0]
		_check(m.is_puppet(), "le monstre n'est pas une marionnette chez le client")
		var synced: bool = await NetTestUtil.wait_until(self, func() -> bool: return bool(m.net_sync.get(&"_has_state")), 20.0)
		_check(synced, "état du monstre jamais reçu")
	await _check_dog(main, local)
	# Interaction : le client ouvre la porte choisie par l'hôte (état voulu « ouverte » envoyé).
	var door_path: String = FileAccess.get_file_as_string(NetTestUtil.DOOR_FILE)
	var door: HouseDoor = main.get_node_or_null(door_path) as HouseDoor if not door_path.is_empty() else null
	_check(door != null, "porte choisie par l'hôte (%s) absente chez le client" % door_path)
	if door != null:
		var it: Interactable = door.get_node("Interactable")
		Interactable.request(it, local)
		_say("porte %s actionnée (ouverte : %s)" % [main.get_path_to(door), door.target > 0.01])
	await _pickup_loot(main, local)
	# Laisse le temps au message de partir, puis on reste jusqu'à ce que l'hôte ferme.
	await NetTestUtil.wait_until(self, func() -> bool: return not bool(net.call(&"is_online")), 30.0)
	_say("fin (%d échec(s), pire image %d ms)" % [_failures.size(), _worst_frame_ms])
	await _shutdown()
	quit(1 if not _failures.is_empty() else 0)


## Le chien de l'hôte : marionnette qui reçoit ses états ; le client, tout près, le caresse par l'interaction du
## jeu (NetInteract). Il est inconnu : l'hôte répond par un grognement et un message.
func _check_dog(main: Node, local: Node3D) -> void:
	var dogs: CompanionGame = main.get_node("Companions")
	var come: bool = await NetTestUtil.wait_until(self, func() -> bool: return dogs.first() != null, 20.0)
	_check(come, "chien jamais reçu")
	if not come or local == null:
		return
	var dog: Companion = dogs.first()
	var sync: CompanionSync = dog.get_node("Sync")
	_check(await NetTestUtil.wait_until(self, func() -> bool: return bool(sync.get(&"_has_state")), 10.0), "état du chien jamais reçu")
	_check(dog.brain == null and dog.body.remote, "le chien du client a un cerveau")
	var said: Array[String] = []
	(main.get_node("Survival") as SurvivalGame).items.message.connect(func(t: String) -> void: said.append(t))
	var care: CompanionCare = dog.get_node("Care")
	var answered: Callable = func() -> bool: return said.any(func(t: String) -> bool: return t.contains(dog.dog_name))
	var t0: int = Time.get_ticks_msec()
	while not answered.call() and Time.get_ticks_msec() - t0 < 15000:
		local.global_position = dog.global_position + Vector3(0.9, 0.2, 0.0)
		await NetTestUtil.wait_until(self, func() -> bool: return false, 0.3)
		care.touch.refresh()
		Interactable.request(care.touch.interactable, local)
		await NetTestUtil.wait_until(self, answered, 0.7)
	_check(bool(answered.call()), "caresse sans réponse de l'hôte (%s)" % [said])
	_say("chien %s : %s" % [dog.dog_name, said])


## Survie : le client se place sur un butin au sol et le ramasse (demande à l'hôte, qui vérifie la
## portée) ; il doit le recevoir dans son inventaire, le voir pris et le tenir en main.
func _pickup_loot(main: Node, local: Node3D) -> void:
	var items: SurvivalItems = (main.get_node("Survival") as SurvivalGame).items
	var key: String = NetTestUtil.first_floor_loot(items.loot)
	_check(key != "", "aucun butin au sol chez le client")
	if key == "" or local == null:
		return
	var spot: Vector3 = items.loot.available(key)[1]
	var got: bool = false
	var t0: int = Time.get_ticks_msec()
	while not got and Time.get_ticks_msec() - t0 < 30000:
		local.global_position = spot + Vector3(0.0, 0.3, 0.0)
		await NetTestUtil.wait_until(self, func() -> bool: return false, 0.5)
		items.net_pickup(key)
		got = await NetTestUtil.wait_until(self, func() -> bool: return not items.local_inventory().is_empty(), 2.0)
	_check(got, "butin %s jamais reçu dans l'inventaire" % key)
	_check(items.loot.taken.has(key), "butin %s pris non diffusé au client" % key)
	var me: int = root.multiplayer.get_unique_id()
	var held: bool = await NetTestUtil.wait_until(self, func() -> bool: return items.held.get(me, &"") != &"", 5.0)
	_check(held, "objet en main non diffusé")
	_say("butin %s ramassé" % key)


## Sortie ordonnée, comme un joueur : la déconnexion renvoie au menu (changement de scène différé),
## on le laisse se faire, on libère la scène et on attend les tâches de fond, puis on quitte.
func _shutdown() -> void:
	await NetTestUtil.wait_until(self, func() -> bool:
		return current_scene == null or current_scene.name != &"Main", 5.0)
	if current_scene != null:
		unload_current_scene()
	for i: int in 10:
		await process_frame
	WorkerTasks.finish_all()
	_say("arrêt propre")
