extends SceneTree
## Vidéo d'une vraie partie en réseau local à 3 joueurs (rendu réel, fenêtre). Ce processus héberge
## (ENet 127.0.0.1) et filme ; deux coéquipiers --headless (net_video_client.gd) rejoignent et sont
## pilotés par les ordres de l'hôte (video_bot.gd, mise en scène : net_video_plan.gd).
## Le jeu tourne en temps réel ; chaque image rendue est enregistrée (JPEG + instant), puis
## assemble.gd en fait une vidéo à 30 i/s avec le Movie Maker. À lancer seulement avec l'accord de
## l'utilisateur :
##   godot --path . --resolution 1280x720 -s res://tools/video/net_video.gd -- <dossier_images>
##   godot --path . --resolution 1280x720 --write-movie <sortie>.ogv --fixed-fps 30 \
##       -s res://tools/video/assemble.gd -- <dossier_images>

const BOT := preload("res://tools/video/video_bot.gd")
const PLAN := preload("res://tools/video/net_video_plan.gd")
const SIZE := Vector2i(1280, 720)
## Personnages : hôte, puis chaque coéquipier.
const HOST_CHARACTER := 0
const CLIENT_CHARACTERS: Array[int] = [1, 2]

var _dir: String
var _pids: Array[int] = []
var _capturing: bool = false
var _t0_us: int = 0
var _times: Array[float] = []
var _tasks: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("video")
	DirAccess.make_dir_recursive_absolute(_dir)
	var net: Node = root.get_node("Net")
	VanIntro.mission_enabled = false
	root.get_node("CharacterSync").call(&"choose", HOST_CHARACTER)
	net.call(&"host_enet", "127.0.0.1")
	for i: int in CLIENT_CHARACTERS.size():
		var cargs: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", _dir.path_join("client_%d.log" % i), "-s", "res://tools/video/net_video_client.gd",
			"--", str(CLIENT_CHARACTERS[i])]
		_pids.append(OS.create_process(OS.get_executable_path(), cargs))
	print("VIDEO : clients %s" % str(_pids))
	var joined: bool = await NetTestUtil.wait_until(self, func() -> bool:
		return (net.get(&"roster") as Dictionary).size() == 1 + CLIENT_CHARACTERS.size(), 90.0)
	if not joined:
		await _finish(net, "les clients n'ont pas rejoint")
		return
	net.call(&"start_game")
	var started: bool = await NetTestUtil.wait_until(self, func() -> bool:
		return current_scene != null and current_scene.name == &"Main", 60.0)
	if not started:
		await _finish(net, "scène de partie non chargée")
		return
	var main: Node = current_scene
	_window()
	var ids: Array[int] = []
	for id: Variant in (net.get(&"roster") as Dictionary):
		if int(id) != 1:
			ids.append(int(id))
	ids.sort()
	var ready: bool = await NetTestUtil.wait_until(self, func() -> bool:
		for id: int in ids:
			if not NetPeers.world_ready.has(id):
				return false
		return not bool(main.call(&"in_van")), 400.0)
	if not ready:
		await _finish(net, "mondes jamais prêts")
		return
	var bot: Node = BOT.new()
	main.add_child(bot)
	bot.call(&"setup", main)
	# Maisons proches détaillées chez tous, joueurs posés.
	await NetTestUtil.wait_until(self, func() -> bool: return false, 5.0)
	_calm(main)
	_window()
	var plan := PLAN.new()
	if not plan.build(main, ids):
		await _finish(net, "mise en scène impossible")
		return
	# Les premiers placements (avant 0) se font avant le début de l'enregistrement.
	await plan.run_until(0.0)
	RenderingServer.frame_post_draw.connect(_grab)
	_t0_us = Time.get_ticks_usec()
	_capturing = true
	await plan.run_until(INF)
	_capturing = false
	RenderingServer.frame_post_draw.disconnect(_grab)
	for task: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	var meta := {"times": _times, "captions": plan.captions}
	FileAccess.open(_dir.path_join("frames.json"), FileAccess.WRITE).store_string(JSON.stringify(meta))
	if _times.is_empty():
		await _finish(net, "aucune image capturée")
		return
	print("VIDEO : %d images, %.1f s, %.1f i/s" % [_times.size(), _times[-1], _times.size() / maxf(_times[-1], 0.001)])
	await _finish(net, "")


## Fenêtre à la taille de la vidéo (les réglages du joueur peuvent la mettre en plein écran), souris libre.
func _window() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(SIZE)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Pas de monstre ni d'événement pendant le tournage (ils sont pilotés par l'hôte).
func _calm(main: Node) -> void:
	var world: World = main.get_node("World")
	for m: Node in world.ctx.monsters:
		m.process_mode = Node.PROCESS_MODE_DISABLED
		(m as Node3D).visible = false
	var spawner: Node = main.get_node_or_null("ProcMonsters")
	if spawner != null:
		spawner.process_mode = Node.PROCESS_MODE_DISABLED
	var game: SurvivalGame = main.get_node("Survival") as SurvivalGame
	game.director.process_mode = Node.PROCESS_MODE_DISABLED


## Image rendue : enregistrée en JPEG dans un fil de travail, avec son instant (s).
func _grab() -> void:
	if not _capturing:
		return
	var img: Image = root.get_texture().get_image()
	if img == null or img.is_empty():
		_times.append((Time.get_ticks_usec() - _t0_us) / 1000000.0)
		return
	if img.get_size() != SIZE:
		img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	var path: String = _dir.path_join("f_%05d.jpg" % _times.size())
	_times.append((Time.get_ticks_usec() - _t0_us) / 1000000.0)
	_tasks.append(WorkerThreadPool.add_task(func() -> void: img.save_jpg(path, 0.88)))


func _finish(net: Node, error: String) -> void:
	if not error.is_empty():
		print("VIDEO ÉCHEC : " + error)
	net.call(&"leave", false)
	if current_scene != null:
		unload_current_scene()
	var done: bool = await NetTestUtil.wait_until(self, func() -> bool:
		for pid: int in _pids:
			if pid > 0 and OS.is_process_running(pid):
				return false
		return true, 40.0)
	if not done:
		for pid: int in _pids:
			if pid > 0 and OS.is_process_running(pid):
				OS.kill(pid)
	WorkerTasks.finish_all()
	quit(0 if error.is_empty() else 1)
