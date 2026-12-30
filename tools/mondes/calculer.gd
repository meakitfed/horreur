extends SceneTree
## Calcule au build les données des mondes livrés avec le jeu (WorldLibrary.SEEDS) :
##   godot --headless --path . --fixed-fps 1000 -s res://tools/mondes/calculer.gd -- [--dest dossier] [--jobs N]
## Les mondes sont répartis sur N processus Godot (défaut : selon les cœurs et la mémoire libre). Un monde
## déjà calculé avec la même empreinte de génération (core/ et procgen/ inchangés) n'est pas refait :
## relancer l'outil sans changement ne coûte qu'une vérification. Code de sortie 1 s'il manque un monde.
## Interne : --worker <empreinte> <graines séparées par des virgules>.

const NoTextures: GDScript = preload("res://tools/mondes/no_textures.gd")
const MAX_JOBS := 8
## Mémoire d'un processus, et mémoire laissée au reste du PC (octets).
const JOB_MEMORY := 380 * 1048576
const SPARE_MEMORY := 700 * 1048576
## Rien à noter après la navigation (apparition, monstres).
const LAST_STEP := "navigation"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dest: String = _option(args, "--dest", WorldLibrary.dir())
	if dest.is_relative_path():
		dest = ProjectSettings.globalize_path("res://").path_join(dest)
	DirAccess.make_dir_recursive_absolute(dest)
	var i: int = args.find("--worker")
	if i >= 0:
		await _work(dest, args[i + 1], args[i + 2])
		quit()
		return
	quit(await _dispatch(dest, _option(args, "--jobs", "0").to_int()))


func _option(args: PackedStringArray, name: String, fallback: String) -> String:
	var i: int = args.find(name)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


func _dispatch(dest: String, jobs: int) -> int:
	var t0: int = Time.get_ticks_msec()
	var stamp: String = WorldLibrary.fingerprint()
	_clean(dest)
	var todo: PackedStringArray = _missing(dest, stamp)
	print("Mondes : %d à jour, %d à calculer" % [WorldLibrary.SEEDS.size() - todo.size(), todo.size()])
	if jobs <= 0:
		jobs = _default_jobs()
	jobs = mini(jobs, todo.size())
	print("%d processus" % jobs)
	var pids := PackedInt32Array()
	for k: int in jobs:
		var mine := PackedStringArray()
		for j: int in range(k, todo.size(), jobs):
			mine.append(todo[j])
		pids.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--fixed-fps", "1000", "-s", "res://tools/mondes/calculer.gd", "--", "--dest", dest, "--worker", stamp, ",".join(mine)]))
	var left: int = todo.size()
	while _any_running(pids):
		OS.delay_msec(1000)
		var now: int = _missing(dest, stamp).size()
		if now != left:
			left = now
			print("Mondes : %d / %d (%d s)" % [todo.size() - left, todo.size(), (Time.get_ticks_msec() - t0) / 1000])
	var f := FileAccess.open(dest.path_join(WorldLibrary.VERSION_FILE), FileAccess.WRITE)
	f.store_string(NetConfig.version())
	f.close()
	var missing: PackedStringArray = _missing(dest, stamp)
	if not missing.is_empty():
		printerr("Mondes manquants : ", ", ".join(missing))
		return 1
	var total: int = 0
	for s: int in WorldLibrary.SEEDS:
		total += FileAccess.get_size(WorldLibrary.path_of(s, dest))
	print("Mondes prêts : %d, %.0f Mo, %d s" % [WorldLibrary.SEEDS.size(), total / 1048576.0, (Time.get_ticks_msec() - t0) / 1000])
	return 0


func _default_jobs() -> int:
	var by_memory: int = (int(OS.get_memory_info()["free"]) - SPARE_MEMORY) / JOB_MEMORY
	return clampi(mini(OS.get_processor_count() * 3 / 4, by_memory), 1, MAX_JOBS)


func _any_running(pids: PackedInt32Array) -> bool:
	for pid: int in pids:
		if OS.is_process_running(pid):
			return true
	return false


func _missing(dest: String, stamp: String) -> PackedStringArray:
	var out := PackedStringArray()
	for s: int in WorldLibrary.SEEDS:
		if not WorldLibrary.is_current(WorldLibrary.path_of(s, dest), stamp):
			out.append(str(s))
	return out


## Retire les mondes sortis de la liste et les restes d'un calcul interrompu.
func _clean(dest: String) -> void:
	for f: String in DirAccess.get_files_at(dest):
		if f.ends_with(".tmp") or (f.ends_with(WorldLibrary.EXTENSION) and not WorldLibrary.SEEDS.has(f.get_basename().to_int())):
			DirAccess.remove_absolute(dest.path_join(f))


func _work(dest: String, stamp: String, seeds: String) -> void:
	ResourceLoader.add_resource_format_loader(NoTextures.new(), true)
	for s: String in seeds.split(",", false):
		var memo := WorldMemo.new()
		memo.recording = true
		var out := Node3D.new()
		root.add_child(out)
		await GenPipeline.run(s.to_int(), out, self, memo, LAST_STEP)
		WorldLibrary.write(WorldLibrary.path_of(s.to_int(), dest), memo, stamp)
		out.queue_free()
		await process_frame
