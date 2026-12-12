extends SceneTree
## Client lancé par test_net_e2e.gd (second processus) : rejoint l'hôte ENet local, attend la partie,
## vérifie ce qu'il reçoit (dont le personnage de l'hôte), choisit le personnage 2, puis ouvre la
## première porte fermée du monde (l'hôte vérifie qu'elle s'ouvre chez lui).
## Code de sortie : 0 si tout va bien, 1 si une vérification échoue, 2 si un délai est dépassé.

const LOG: String = "user://net_client.log"

var _failures: Array[String] = []
var _log: FileAccess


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


func _run() -> void:
	var net: Node = root.get_node("Net")
	_say("connexion")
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
	# Interaction : le client ouvre la première porte fermée (état voulu « ouverte » envoyé).
	var door: HouseDoor = NetTestUtil.first_closed_door(world)
	_check(door != null, "aucune porte fermée chez le client")
	if door != null:
		var it: Interactable = door.get_node("Interactable")
		Interactable.request(it, local)
		_say("porte %s actionnée (ouverte : %s)" % [main.get_path_to(door), door.target > 0.01])
	# Laisse le temps au message de partir, puis on reste jusqu'à ce que l'hôte ferme.
	await NetTestUtil.wait_until(self, func() -> bool: return not bool(net.call(&"is_online")), 30.0)
	_say("fin (%d échec(s))" % _failures.size())
	quit(1 if not _failures.is_empty() else 0)
