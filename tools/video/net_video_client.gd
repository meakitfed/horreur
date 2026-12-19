extends SceneTree
## Coéquipier de la vidéo réseau (lancé --headless par tools/video/net_video.gd) : rejoint l'hôte ENet
## local avec le personnage donné, puis obéit aux ordres de l'hôte (video_bot.gd) jusqu'à la fin.
##   godot --headless --path . -s res://tools/video/net_video_client.gd -- <personnage>

const BOT := preload("res://tools/video/video_bot.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var who: int = int(args[0]) if args.size() > 0 else 2
	var net: Node = root.get_node("Net")
	VanIntro.mission_enabled = false
	root.get_node("CharacterSync").call(&"choose", who)
	net.call(&"join_enet", "127.0.0.1")
	var in_game: bool = await NetTestUtil.wait_until(self, func() -> bool:
		return current_scene != null and current_scene.name == &"Main", 120.0)
	if not in_game:
		print("VIDEO CLIENT : partie jamais lancée")
		quit(2)
		return
	var main: Node = current_scene
	var bot: Node = BOT.new()
	main.add_child(bot)
	bot.call(&"setup", main)
	print("VIDEO CLIENT : prêt (personnage %d)" % who)
	# Jusqu'à la fin de la session (l'hôte ferme), au plus 15 minutes.
	await NetTestUtil.wait_until(self, func() -> bool:
		return current_scene == null or current_scene.name != &"Main" or not bool(net.call(&"is_online")), 900.0)
	if current_scene != null and current_scene.name == &"Main":
		unload_current_scene()
	for i: int in 10:
		await process_frame
	WorkerTasks.finish_all()
	quit(0)
