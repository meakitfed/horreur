extends SceneTree
## Vérifie des assets importés (après godot --headless --path . --import) :
##   godot --headless --path . -s res://tools/assets/check_asset.gd -- <dossier|.gltf|.tres res://>...
## Modèle : se charge, dimensions, triangles, matériau .tres externe avec textures, compression VRAM.
## Surface : matériau et textures. Signale ce qui est trop lourd.

const Mesh3 := preload("res://tools/assets/fab_mesh.gd")
const MAX_TRIS := 50000
const MAX_TEX := 2048
const MAX_FOLDER_MB := 40.0

var _bad: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		var p: String = a.replace("\\", "/")
		if DirAccess.dir_exists_absolute(p):
			var id: String = p.trim_suffix("/").get_file()
			p = p.path_join(id + ".gltf") if FileAccess.file_exists(p.path_join(id + ".gltf")) else p.path_join(id + ".tres")
		if p.ends_with(".gltf") or p.ends_with(".glb"):
			_check_model(p)
		else:
			_check_material_file(p)
	quit(1 if _bad > 0 else 0)


func _check_model(path: String) -> void:
	var notes: Array[String] = []
	var heavy: Array[String] = []
	if not ResourceLoader.exists(path):
		_report(path, "ÉCHEC", ["introuvable ou pas importé (lancer --import)"], [])
		return
	var scene: PackedScene = load(path)
	var root: Node = scene.instantiate() if scene != null else null
	if not root is Node3D:
		_report(path, "ÉCHEC", ["ne s'instancie pas en Node3D"], [])
		if root != null:
			root.free()
		return
	var m: Array = Mesh3.measure(root as Node3D)
	var box: AABB = m[0]
	var tris: int = m[1]
	notes.append("%.2f x %.2f x %.2f m (bas y=%.2f), %d triangles" % [box.size.x, box.size.y, box.size.z, box.position.y, tris])
	if tris > MAX_TRIS:
		heavy.append("%d triangles > %d" % [tris, MAX_TRIS])
	if box.size[box.size.max_axis_index()] > 30.0 or box.size[box.size.max_axis_index()] < 0.01:
		heavy.append("échelle suspecte")
	var mats: Dictionary[String, bool] = {}
	for n: Node in Mesh3.mesh_nodes(root):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(i)
			mats[mat.resource_path if mat != null and not mat.resource_path.is_empty() else "<intégré>"] = true
	for mp: String in mats.keys():
		if mp == "<intégré>":
			heavy.append("matériau intégré au glTF (le .tres externe n'est pas branché)")
		else:
			_check_material(load(mp) as BaseMaterial3D, mp, notes, heavy)
	root.free()
	_check_folder(path.get_base_dir(), heavy)
	_report(path, "ALERTE" if not heavy.is_empty() else "OK", notes, heavy)


func _check_material_file(path: String) -> void:
	var notes: Array[String] = []
	var heavy: Array[String] = []
	if not ResourceLoader.exists(path):
		_report(path, "ÉCHEC", ["introuvable"], [])
		return
	_check_material(load(path) as BaseMaterial3D, path, notes, heavy)
	_check_folder(path.get_base_dir(), heavy)
	_report(path, "ALERTE" if not heavy.is_empty() else "OK", notes, heavy)


func _check_material(mat: BaseMaterial3D, path: String, notes: Array[String], heavy: Array[String]) -> void:
	if mat == null:
		heavy.append("matériau illisible : " + path)
		return
	var texs: Dictionary[String, Texture2D] = {"albedo": mat.albedo_texture,
		"normal": mat.normal_texture if mat.normal_enabled else null}
	if mat is ORMMaterial3D:
		texs["orm"] = (mat as ORMMaterial3D).orm_texture
	var parts: Array[String] = []
	for k: String in texs.keys():
		var t: Texture2D = texs[k]
		if t == null:
			if k != "orm":
				heavy.append("texture %s absente" % k)
			continue
		parts.append("%s %dx%d%s" % [k, t.get_width(), t.get_height(), "" if _vram(t) else " (pas VRAM)"])
		if maxi(t.get_width(), t.get_height()) > MAX_TEX:
			heavy.append("%s : %d px > %d" % [k, maxi(t.get_width(), t.get_height()), MAX_TEX])
	notes.append("%s %s : %s" % [mat.get_class(), path.get_file(), ", ".join(parts)])


func _vram(t: Texture2D) -> bool:
	var imp: String = t.resource_path + ".import"
	return FileAccess.file_exists(imp) and FileAccess.get_file_as_string(imp).contains("\"vram_texture\": true")


func _check_folder(dir: String, heavy: Array[String]) -> void:
	var mb: float = _bytes(dir) / 1048576.0
	if mb > MAX_FOLDER_MB:
		heavy.append("dossier %.0f Mo > %.0f" % [mb, MAX_FOLDER_MB])


func _bytes(dir: String) -> int:
	var total: int = 0
	for f: String in DirAccess.get_files_at(dir):
		var fa := FileAccess.open(dir.path_join(f), FileAccess.READ)
		if fa != null:
			total += fa.get_length()
	for d: String in DirAccess.get_directories_at(dir):
		total += _bytes(dir.path_join(d))
	return total


func _report(path: String, status: String, notes: Array[String], heavy: Array[String]) -> void:
	if status != "OK":
		_bad += 1 if status == "ÉCHEC" else 0
	print("RÉSULTAT %s %s" % [status, path])
	for n: String in notes:
		print("   " + n)
	for h: String in heavy:
		print("   LOURD/ALERTE : " + h)
