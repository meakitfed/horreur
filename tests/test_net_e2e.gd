extends TestCase
## Partie en réseau de bout en bout, en ENet local : ce processus héberge, un second processus Godot
## (tests/net_client.gd) rejoint. Vérifie : liste des joueurs, lancement, même graine générée des
## deux côtés (world_ready), position du client reçue, personnages choisis vus des deux côtés,
## porte (fermée) ouverte par le client vue ouverte chez l'hôte, butin ramassé par le client (inventaire
## tenu par l'hôte), et les vérifications du client
## (code de sortie).

## Sortie complète du moteur chez le client (affichée en cas d'échec).
const ENGINE_LOG: String = "user://net_client_engine.log"

## Plus longue image de l'hôte (ms) : un fil principal bloqué trop longtemps coupe la connexion.
var _worst_frame_ms: int = 0
var _last_frame: int = 0


func run(tree: SceneTree) -> void:
	var net: Node = tree.root.get_node("Net")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://net_client.log"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(NetTestUtil.DOOR_FILE))
	tree.root.get_node("CharacterSync").call(&"choose", 1)
	net.call(&"host_enet", "127.0.0.1")
	check(bool(net.call(&"is_online")), "l'hôte ENet n'a pas démarré")
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--fixed-fps", "120", "--log-file", ProjectSettings.globalize_path(ENGINE_LOG), "-s", "res://tests/net_client.gd"]
	var pid: int = OS.create_process(OS.get_executable_path(), args)
	check(pid > 0, "client non lancé")
	if pid <= 0:
		net.call(&"leave", false)
		return
	_last_frame = Time.get_ticks_msec()
	tree.process_frame.connect(_measure_frame)

	var joined: bool = await NetTestUtil.wait_until(tree, func() -> bool:
		var roster: Dictionary = net.get(&"roster")
		return roster.size() == 2, 60.0)
	check(joined, "le client n'a pas rejoint le lobby")
	if not joined:
		await _finish(tree, net, pid)
		return
	net.call(&"start_game")
	var started: bool = await NetTestUtil.wait_until(tree, func() -> bool:
		return tree.current_scene != null and tree.current_scene.name == &"Main", 30.0)
	check(started, "scène de partie non chargée chez l'hôte")
	if not started:
		await _finish(tree, net, pid)
		return
	var main: Node = tree.current_scene
	var world: World = main.get_node("World")
	var client_id: int = 0
	for id: Variant in (net.get(&"roster") as Dictionary):
		if int(id) != 1:
			client_id = int(id)
	var client_ready: bool = await NetTestUtil.wait_until(tree, func() -> bool:
		return NetPeers.world_ready.has(client_id), 240.0)
	check(client_ready, "le client n'a jamais signalé son monde prêt")
	print("hôte : graine %d, client %d prêt" % [int(main.get(&"world_seed")), client_id])
	# Porte choisie avant que le client ne puisse agir (il attend de sortir de la camionnette).
	var door: HouseDoor = NetTestUtil.first_closed_door(world)
	check(door != null, "aucune porte fermée chez l'hôte")
	if door != null:
		FileAccess.open(NetTestUtil.DOOR_FILE, FileAccess.WRITE).store_string(str(main.get_path_to(door)))
	var out_of_van: bool = await NetTestUtil.wait_until(tree, func() -> bool: return not bool(main.call(&"in_van")), 30.0)
	check(out_of_van, "l'hôte ne descend pas de la camionnette alors que les deux mondes sont prêts")

	var players: Node = main.get_node("Players")
	check(players.get_child_count() == 2, "%d joueurs chez l'hôte" % players.get_child_count())
	var client_player: Node3D = players.get_node_or_null(str(client_id)) as Node3D
	check(client_player != null, "joueur du client absent chez l'hôte")
	if client_player != null:
		var moved: bool = await NetTestUtil.wait_until(tree, func() -> bool:
			return client_player.global_position.y > -400.0, 20.0)
		check(moved, "position du client jamais reçue")
		check(not bool(client_player.call(&"is_local_player")), "le joueur du client est local chez l'hôte")
		var avatar: PlayerAvatar = client_player.get_node("Avatar")
		var chosen: bool = await NetTestUtil.wait_until(tree, func() -> bool: return avatar.index == 2, 10.0)
		check(chosen, "personnage du client non reçu chez l'hôte (%d au lieu de 2)" % avatar.index)

	if door != null:
		var opened: bool = await NetTestUtil.wait_until(tree, func() -> bool: return door.target > 0.01, 90.0)
		check(opened, "la porte ouverte par le client ne s'ouvre pas chez l'hôte (%s)" % main.get_path_to(door))
	# Survie : le client ramasse un butin (net_client.gd) ; l'hôte le met dans son inventaire.
	var items: SurvivalItems = (main.get_node("Survival") as SurvivalGame).items
	var picked: bool = await NetTestUtil.wait_until(tree, func() -> bool: return not items.inventory_of(client_id).is_empty(), 90.0)
	check(picked, "butin ramassé par le client absent de son inventaire chez l'hôte")
	check(not picked or not items.loot.taken.is_empty(), "butin ramassé non marqué pris chez l'hôte")
	await _finish(tree, net, pid)


func _measure_frame() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_frame > 2000:
		print("hôte : image de %d ms" % (now - _last_frame))
	_worst_frame_ms = maxi(_worst_frame_ms, now - _last_frame)
	_last_frame = now


## Ferme la session (le client quitte alors) et récupère son code de sortie.
func _finish(tree: SceneTree, net: Node, pid: int) -> void:
	await physics_frames(tree, 30)
	tree.process_frame.disconnect(_measure_frame)
	print("hôte : pire image %d ms" % _worst_frame_ms)
	tree.root.get_node("CharacterSync").call(&"choose", 0)
	net.call(&"leave", false)
	if tree.current_scene != null:
		tree.unload_current_scene()
	var done: bool = await NetTestUtil.wait_until(tree, func() -> bool: return not OS.is_process_running(pid), 60.0)
	if not done:
		OS.kill(pid)
		check(false, "le client ne s'est pas arrêté")
		return
	var log_text: String = FileAccess.get_file_as_string("user://net_client.log")
	for line: String in log_text.split("\n", false):
		print("  [client] " + line)
	var code: int = OS.get_process_exit_code(pid)
	if code != 0:
		var lines: PackedStringArray = FileAccess.get_file_as_string(ENGINE_LOG).split("\n", false)
		for i: int in range(maxi(lines.size() - 40, 0), lines.size()):
			print("  [client moteur] " + lines[i])
	check(code == 0, "le client a échoué (code %d, voir les lignes « CLIENT » ci-dessus)" % code)
