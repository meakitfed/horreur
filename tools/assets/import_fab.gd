extends SceneTree
## Import d'assets Fab / Megascans (zip ou dossier déjà extrait) dans assets/library/.
##   godot --headless --path . -s res://tools/assets/import_fab.gd -- <zip|dossier>... [options]
## Options : --type object|surface|plant  --category <cat>  --name <id>  --url <lien Fab>
##   --scale <f>  --tex <px>  --flip-normal auto|yes|no  --far  --force  --dry
## Un dossier contenant des zips = un asset par zip. Les zips ne sont jamais modifiés ni effacés ;
## l'extraction se fait sous %TEMP%/horreur_fab_import et rien n'y est exécuté.
## Ensuite : godot --headless --path . --import, puis tools/assets/check_asset.gd (skill /import-asset).

const Unpack := preload("res://tools/assets/fab_unpack.gd")
const Scan := preload("res://tools/assets/fab_scan.gd")
const Mesh3 := preload("res://tools/assets/fab_mesh.gd")
const Tex := preload("res://tools/assets/fab_textures.gd")
const Out := preload("res://tools/assets/fab_output.gd")

const LIB := "res://assets/library"
const DEFAULT_CATEGORY: Dictionary[String, String] = {"object": "decor", "plant": "plant", "surface": "misc"}
## Sous cette dimension max (m), textures en 1K.
const SMALL_OBJECT := 0.5

var _opts: Dictionary = {}
var _failed: int = 0
var _visibility: String = "?"
## Dossier créé par l'import en cours (effacé s'il échoue).
var _new_folder: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var inputs: PackedStringArray = _parse(OS.get_cmdline_user_args())
	if inputs.is_empty():
		print("usage : -- <zip|dossier>... [--type ..] [--category ..] [--name ..] [--url ..] [--dry]")
		quit(1)
		return
	_visibility = Out.repo_visibility()
	print("Dépôt GitHub : %s%s" % [_visibility, "" if _visibility == "PRIVATE" else " -> assets Fab gardés hors git (.gitignore local)"])
	for p: String in inputs:
		_import(p)
	quit(1 if _failed > 0 else 0)


func _parse(args: PackedStringArray) -> PackedStringArray:
	var inputs := PackedStringArray()
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		if a in ["--far", "--force", "--dry"]:
			_opts[a.trim_prefix("--")] = true
		elif a.begins_with("--") and i + 1 < args.size():
			_opts[a.trim_prefix("--")] = args[i + 1]
			i += 1
		else:
			var p: String = a.replace("\\", "/")
			if DirAccess.dir_exists_absolute(p) and _has_zip(p):
				for f: String in DirAccess.get_files_at(p):
					if f.get_extension().to_lower() == "zip":
						inputs.append(p.path_join(f))
			else:
				inputs.append(p)
		i += 1
	if inputs.size() > 1 and (_opts.has("name") or _opts.has("url")):
		print("ALERTE : --name / --url ne valent que pour un seul asset, ignorés")
		_opts.erase("name")
		_opts.erase("url")
	return inputs


func _has_zip(dir: String) -> bool:
	for f: String in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "zip":
			return true
	return false


func _import(input: String) -> void:
	var log: Array[String] = []
	var dir: String = input
	var temp: bool = false
	if FileAccess.file_exists(input) and input.get_extension().to_lower() == "zip":
		dir = Unpack.unpack(input, log)
		temp = true
	elif not DirAccess.dir_exists_absolute(input):
		log.append("introuvable")
		dir = ""
	if dir.is_empty():
		_fail(input, log)
		return
	var info: Dictionary = Scan.scan(dir, Unpack.list_files(dir), input.get_file())
	var type: String = String(_opts.get("type", info["type"]))
	var id: String = Scan.snake(String(_opts.get("name", info["name"])))
	var cat: String = Scan.snake(String(_opts.get("category", DEFAULT_CATEGORY.get(type, "decor"))))
	var maps: Dictionary = info["maps"]
	print("\n== %s -> %s (%s, catégorie %s)" % [input.get_file(), id, type, cat])
	print("   maillages : %d, cartes : %s" % [(info["meshes"] as Array).size(), ", ".join(maps.keys())])
	if _opts.has("dry"):
		for m: Dictionary in info["meshes"]:
			print("   - %s (LOD %d)" % [String(m["path"]).get_file(), int(m["lod"])])
		_flush(log, temp, dir)
		return
	var folder: String = "%s/%s/%s/%s" % [LIB, "textures" if type == "surface" else "models", cat, id]
	if DirAccess.dir_exists_absolute(folder) and not _opts.has("force"):
		log.append("dossier déjà présent : %s (--force pour remplacer)" % folder)
		_fail(input, log, temp, dir)
		return
	var created: bool = not DirAccess.dir_exists_absolute(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	_new_folder = folder if created else ""
	var ignored: bool = Out.guard(folder, _visibility)
	var report: String = ""
	var tex_dir: String = folder
	var target: int = 2048
	var lod: int = 0
	var mat_name: String = id + "_mat"
	var gltfs: Array[String] = []
	if type != "surface":
		var opts: Array[Dictionary] = Mesh3.options(info["meshes"], log)
		if opts.is_empty():
			log.append("aucun maillage lisible")
			_fail(input, log, temp, dir)
			return
		var ci: int = Mesh3.choose(opts, type)
		var opt: Dictionary = opts[ci]
		lod = maxi(0, int(opt["lod"]))
		var root: Node3D = Mesh3.build(opt, log)
		var m: Array = Mesh3.measure(root)
		var s: float = Mesh3.auto_scale(m[0], float(_opts.get("scale", 0.0)), log)
		var size: Vector3 = (m[0] as AABB).size * s
		target = 1024 if size[size.max_axis_index()] < SMALL_OBJECT else 2048
		var gp: String = folder.path_join(id + ".gltf")
		var err: Error = Mesh3.export_gltf(root, s, gp, mat_name)
		root.free()
		if err != OK:
			log.append("export glTF : " + error_string(err))
			_fail(input, log, temp, dir)
			return
		gltfs.append(gp)
		var heavy: bool = int(opt["tris"]) > int(Mesh3.BUDGET.get(type, 50000))
		report = "LOD %d (%s, %d triangles%s), %.2f x %.2f x %.2f m, échelle %s" % [lod,
			String(opt["file"]).get_file(), int(opt["tris"]), " : LOURD" if heavy else "", size.x, size.y, size.z, str(s)]
		if _opts.has("far") and ci < opts.size() - 1 and int(opts.back()["tris"]) * 4 < int(opt["tris"]):
			var far_root: Node3D = Mesh3.build(opts.back(), log)
			var fp: String = folder.path_join(id + "_far.gltf")
			if far_root != null and Mesh3.export_gltf(far_root, s, fp, mat_name) == OK:
				gltfs.append(fp)
				report += ", LOD lointain %d triangles" % int(opts.back()["tris"])
			if far_root != null:
				far_root.free()
		tex_dir = folder.path_join("textures")
		DirAccess.make_dir_recursive_absolute(tex_dir)
	target = int(_opts.get("tex", target))
	var res_maps: Dictionary = _textures(maps, tex_dir.path_join(id), target, lod, type == "plant", log)
	var mat_path: String = folder.path_join((id if type == "surface" else mat_name) + ".tres")
	Out.write_material(mat_path, mat_name if type != "surface" else id, res_maps, type == "plant")
	for gp: String in gltfs:
		Mesh3.write_import(gp, mat_name, mat_path)
	var url: String = String(_opts.get("url", ""))
	var title: String = String((info["meta"] as Dictionary).get("name", id.capitalize()))
	Out.add_credit(id, folder.trim_prefix("res://"), title, url)
	_new_folder = ""
	print("RÉSULTAT OK %s : %s" % [id, folder])
	if not report.is_empty():
		print("   " + report)
	print("   textures (cible %d px) : %s" % [target, ", ".join(res_maps.values().map(func(p: String) -> String: return p.get_file()))])
	if ignored:
		print("   ALERTE : dépôt %s -> dossier ignoré par git (.gitignore local), ne pas le brancher dans un fichier commité" % _visibility)
	_flush(log, temp, dir)


## Textures -> {albedo, normal, orm} (chemins res://).
func _textures(maps: Dictionary, base: String, target: int, lod: int, plant: bool, log: Array[String]) -> Dictionary:
	var out: Dictionary = {}
	var alb: Image = Tex.load_fit(Tex.pick(maps.get("albedo", []), target, lod), target, log)
	if alb == null:
		log.append("ALERTE : pas d'albédo")
	else:
		if plant and maps.has("opacity"):
			alb = Tex.with_alpha(alb, Tex.load_fit(Tex.pick(maps["opacity"], target, lod), target, log))
		out["albedo"] = Tex.save(alb, "%s_diff_%s" % [base, Tex.res_suffix(alb)], false, log)
	var nor: Image = Tex.load_fit(Tex.pick(maps.get("normal", []), target, lod), target, log)
	if nor != null:
		if _flip_needed(maps, nor, target, lod, log):
			nor = Tex.flip_green(nor)
			log.append("normal map : vert inversé (DirectX -> OpenGL)")
		out["normal"] = Tex.save(nor, "%s_nor_gl_%s" % [base, Tex.res_suffix(nor)], true, log)
	var orm: Image = Tex.load_fit(Tex.pick(maps.get("orm", []), target, lod), target, log)
	if orm == null:
		var ao: Image = Tex.load_fit(Tex.pick(maps.get("ao", []), target, lod), target, log)
		var gloss: bool = not maps.has("rough") and maps.has("gloss")
		var rough: Image = Tex.load_fit(Tex.pick(maps.get("gloss" if gloss else "rough", []), target, lod), target, log)
		var metal: Image = Tex.load_fit(Tex.pick(maps.get("metal", []), target, lod), target, log)
		var ref: Image = rough if rough != null else (ao if ao != null else alb)
		if ref != null and (ao != null or rough != null or metal != null):
			orm = Tex.pack_orm(ao, rough, metal, gloss, ref.get_width(), ref.get_height())
	if orm != null:
		out["orm"] = Tex.save(orm, "%s_arm_%s" % [base, Tex.res_suffix(orm)], false, log)
	return out


func _flip_needed(maps: Dictionary, nor: Image, target: int, lod: int, log: Array[String]) -> bool:
	var mode: String = String(_opts.get("flip-normal", "auto"))
	if mode in ["yes", "no"]:
		return mode == "yes"
	var path: String = Tex.pick(maps["normal"], target, lod)
	for e: Dictionary in maps["normal"]:
		if String(e["path"]) == path and String(e["conv"]) != "":
			log.append("normal map : convention %s lue dans le nom" % String(e["conv"]))
			return String(e["conv"]) == "dx"
	var h: Image = Tex.load_fit(Tex.pick(maps.get("height", []), 1024, lod), 1024, log)
	var dx: int = Tex.detect_dx(nor, h, log)
	if dx < 0:
		log.append("ALERTE normal map : convention indécidable (pas de hauteur), gardée telle quelle (OpenGL supposé ; --flip-normal yes si le relief paraît inversé)")
	return dx == 1


func _fail(input: String, log: Array[String], temp: bool = false, dir: String = "") -> void:
	_failed += 1
	print("RÉSULTAT ÉCHEC %s" % input.get_file())
	if _new_folder.begins_with(LIB + "/"):
		_remove_tree(_new_folder)
		_new_folder = ""
	_flush(log, temp, dir)


func _flush(log: Array[String], temp: bool, dir: String) -> void:
	for l: String in log:
		print("   " + l)
	if temp:
		Unpack.clear(dir)


func _remove_tree(dir: String) -> void:
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(d))
	DirAccess.remove_absolute(dir)
