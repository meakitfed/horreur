extends SceneTree
## Construit assets/library/catalog.tres à partir de assets/library/catalog_source.json.
##   godot --headless --path . --import
##   godot --headless --path . -s res://core/catalog/build_catalog.gd
## - Découvre les assets déposés sans entrée (modèle models/<cat>/<id>/<id>.gltf, matériau
##   textures/<cat>/<id>/<id>_diff*.jpg, tableau paintings/<id>.jpg) et leur ajoute une entrée
##   par défaut dans catalog_source.json (à compléter : étiquettes).
## - Matériaux : écrit un ORMMaterial3D <id>.tres à côté des textures (diff, nor_gl, arm = ORM).
## - Modèles : mesure l'AABB et les triangles, normalise l'échelle sur la taille de référence
##   (reference_size, dimensions annoncées par la source) si l'unité diffère, et calcule l'ancrage selon place:*.
## Champs JSON d'une entrée : id, kind (model|material|image), category, path, tags,
## et en option parts (préfixes des nœuds à garder), weight, collision (none|box|convex), scale (forcée), reference_size [m],
## real_size [m] (matériau : répétition ; image : toile), title, credit, source_url.

const LIB := "res://assets/library"
const SOURCE := LIB + "/catalog_source.json"
const HEAVY_TRIANGLES := 50000
const SMALL_NO_COLLISION := 0.35
const DEFAULT_COLLISION: Dictionary[StringName, AssetEntry.Collision] = {
	&"box": AssetEntry.Collision.BOX,
	&"furniture_seat": AssetEntry.Collision.CONVEX,
	&"furniture_table": AssetEntry.Collision.CONVEX,
	&"furniture_storage": AssetEntry.Collision.BOX,
	&"furniture_bed": AssetEntry.Collision.BOX,
	&"appliance": AssetEntry.Collision.BOX,
	&"decor": AssetEntry.Collision.CONVEX,
	&"tool": AssetEntry.Collision.CONVEX,
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var text: String = FileAccess.get_file_as_string(SOURCE)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("catalog_source.json illisible")
		quit(1)
		return
	var src: Dictionary = parsed
	var raw: Array = src["entries"]
	var items: Array[Dictionary] = []
	for v: Variant in raw:
		items.append(v as Dictionary)
	var added: int = _discover(items)
	if added > 0:
		_write_source(String(src.get("_doc", "")), items)
		print("%d entrée(s) découverte(s) ajoutée(s) à catalog_source.json" % added)
	var cat := AssetCatalog.new()
	var errors: int = 0
	for d: Dictionary in items:
		var e: AssetEntry = _build(d)
		if e == null:
			errors += 1
			continue
		cat.entries.append(e)
	cat.entries.sort_custom(func(a: AssetEntry, b: AssetEntry) -> bool: return String(a.id) < String(b.id))
	var err: Error = ResourceSaver.save(cat, LIB + "/catalog.tres")
	print("catalogue : %d entrées, %d erreur(s), sauvegarde %s" % [cat.entries.size(), errors, error_string(err)])
	quit(1 if errors > 0 or err != OK else 0)


# --- découverte des assets sans entrée

func _discover(items: Array[Dictionary]) -> int:
	var known: Dictionary[String, bool] = {}
	for d: Dictionary in items:
		known[String(d["path"])] = true
	var added: int = 0
	for cat: String in DirAccess.get_directories_at(LIB + "/models"):
		for aid: String in DirAccess.get_directories_at("%s/models/%s" % [LIB, cat]):
			var p: String = "%s/models/%s/%s/%s.gltf" % [LIB, cat, aid, aid]
			if FileAccess.file_exists(p) and not known.has(p) and not _local_only(p.get_base_dir()):
				items.append({"id": aid.to_lower(), "kind": "model", "category": cat, "path": p,
					"tags": ["place:floor", "room:any", "state:worn"]})
				added += 1
	for cat: String in DirAccess.get_directories_at(LIB + "/textures"):
		for aid: String in DirAccess.get_directories_at("%s/textures/%s" % [LIB, cat]):
			var p: String = "%s/textures/%s/%s/%s.tres" % [LIB, cat, aid, aid]
			if not known.has(p) and not _find_map(p.get_base_dir(), "_diff").is_empty() and not _local_only(p.get_base_dir()):
				items.append({"id": aid.to_lower(), "kind": "material", "category": cat, "path": p,
					"tags": ["room:any", "state:worn"], "real_size": [1.0, 1.0]})
				added += 1
	for f: String in DirAccess.get_files_at(LIB + "/paintings"):
		var p: String = "%s/paintings/%s" % [LIB, f]
		if (f.ends_with(".jpg") or f.ends_with(".png")) and not known.has(p):
			items.append({"id": f.get_basename().to_lower(), "kind": "image", "category": "painting", "path": p,
				"tags": ["place:wall", "room:any", "state:worn"], "real_size": [0.5, 0.6]})
			added += 1
	return added


func _write_source(doc: String, items: Array[Dictionary]) -> void:
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["id"]) < String(b["id"]))
	var lines := PackedStringArray()
	for d: Dictionary in items:
		lines.append("  " + JSON.stringify(d, "", false))
	var f: FileAccess = FileAccess.open(SOURCE, FileAccess.WRITE)
	f.store_string("{\n \"_doc\": %s,\n \"entries\": [\n%s\n ]\n}\n" % [JSON.stringify(doc), ",\n".join(lines)])
	f.close()


# --- construction d'une entrée

func _build(d: Dictionary) -> AssetEntry:
	var e := AssetEntry.new()
	e.id = StringName(String(d["id"]))
	e.path = String(d["path"])
	e.category = StringName(String(d["category"]))
	for t: Variant in (d.get("tags", []) as Array):
		e.tags.append(String(t))
	e.weight = float(d.get("weight", 1.0))
	e.credit = String(d.get("credit", ""))
	e.source_url = String(d.get("source_url", ""))
	if d.has("title"):
		e.credit = "« %s », %s" % [String(d["title"]), e.credit]
	match String(d["kind"]):
		"model":
			e.kind = AssetEntry.Kind.MODEL
			if not _build_model(e, d):
				return null
		"material":
			e.kind = AssetEntry.Kind.MATERIAL
			if not _build_material(e, d):
				return null
		"image":
			e.kind = AssetEntry.Kind.IMAGE
			var rs: Array = d.get("real_size", [0.5, 0.6])
			e.size = Vector3(float(rs[0]), float(rs[1]), 0.0)
			if not ResourceLoader.exists(e.path):
				push_error("image introuvable : " + e.path)
				return null
		_:
			push_error("kind inconnu pour " + String(e.id))
			return null
	return e


## Asset Fab gardé hors git (dépôt public, tools/assets/import_fab.gd) : pas d'entrée automatique,
## sinon le catalogue commité référencerait des fichiers absents du dépôt.
func _local_only(dir: String) -> bool:
	var gi: String = dir.path_join(".gitignore")
	if FileAccess.file_exists(gi) and FileAccess.get_file_as_string(gi).contains("Asset Fab"):
		print("ignoré (asset Fab local, hors git) : " + dir)
		return true
	return false


func _build_material(e: AssetEntry, d: Dictionary) -> bool:
	var dir: String = e.path.get_base_dir()
	var diff: String = _find_map(dir, "_diff")
	var nor: String = _find_map(dir, "_nor_gl")
	var arm: String = _find_map(dir, "_arm")
	if diff.is_empty():
		push_error("matériau sans _diff : " + dir)
		return false
	var m := ORMMaterial3D.new()
	m.resource_name = String(e.id)
	m.albedo_texture = load(diff)
	if not nor.is_empty():
		m.normal_enabled = true
		m.normal_texture = load(nor)
	if not arm.is_empty():
		m.orm_texture = load(arm)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if e.has_tag("use:curtain"):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var err: Error = ResourceSaver.save(m, e.path)
	if err != OK:
		push_error("sauvegarde du matériau %s : %s" % [e.path, error_string(err)])
		return false
	var rs: Array = d.get("real_size", [1.0, 1.0])
	e.size = Vector3(float(rs[0]), float(rs[1]), 0.0)
	return true


func _find_map(dir: String, suffix: String) -> String:
	for f: String in DirAccess.get_files_at(dir):
		if f.contains(suffix) and (f.ends_with(".jpg") or f.ends_with(".png")):
			return dir + "/" + f
	return ""


func _build_model(e: AssetEntry, d: Dictionary) -> bool:
	if not ResourceLoader.exists(e.path):
		push_error("modèle introuvable (import fait ?) : " + e.path)
		return false
	var scene: PackedScene = load(e.path)
	var root: Node = scene.instantiate()
	for pr: Variant in (d.get("parts", []) as Array):
		e.parts.append(String(pr))
	AssetEntry.keep_parts(root, e.parts)
	var acc: Array = [AABB(), false, 0]  # aabb, initialisée, triangles
	_measure(root, Transform3D.IDENTITY, acc)
	root.free()
	if not bool(acc[1]):
		push_error("modèle sans maillage : " + e.path)
		return false
	var box: AABB = acc[0]
	e.triangles = int(acc[2])
	# Échelle : forcée, ou normalisée sur reference_size quand le modèle est manifestement dans une
	# autre unité (rapport médian des dimensions triées hors de [1/1,5 ; 1,5], ex. modèle en cm).
	# Les petits écarts viennent de références imprécises : on garde alors la taille du modèle.
	var s: float = 1.0
	if d.has("scale"):
		s = float(d["scale"])
	elif d.has("reference_size"):
		var ref: Array = d["reference_size"]
		var r := [float(ref[0]), float(ref[1]), float(ref[2])]
		var m := [box.size.x, box.size.y, box.size.z]
		r.sort()
		m.sort()
		var ratios: Array[float] = []
		for i: int in 3:
			if float(m[i]) > 0.0:
				ratios.append(float(r[i]) / float(m[i]))
		ratios.sort()
		if not ratios.is_empty():
			var med: float = ratios[ratios.size() / 2]
			if med > 1.5 or med < 1.0 / 1.5:
				s = med
	e.scale = s
	e.size = box.size * s
	# Ancrage selon la première étiquette place:*.
	var c: Vector3 = box.get_center()
	var place: PackedStringArray = e.tag_values("place")
	var p: String = place[0] if not place.is_empty() else "floor"
	match p:
		"wall":
			e.offset = -Vector3(c.x, c.y, box.position.z)
		"ceiling", "ceiling_hung":
			e.offset = -Vector3(c.x, box.end.y, c.z)
		_:
			e.offset = -Vector3(c.x, box.position.y, c.z)
	# Collision suggérée.
	if d.has("collision"):
		e.collision = {"none": AssetEntry.Collision.NONE, "box": AssetEntry.Collision.BOX,
			"convex": AssetEntry.Collision.CONVEX}.get(String(d["collision"]), AssetEntry.Collision.NONE)
	elif e.size[e.size.max_axis_index()] < SMALL_NO_COLLISION or p in ["wall", "ceiling", "ceiling_hung"]:
		e.collision = AssetEntry.Collision.NONE
	else:
		e.collision = DEFAULT_COLLISION.get(e.category, AssetEntry.Collision.NONE)
	if e.triangles > HEAVY_TRIANGLES and not e.has_tag("budget:heavy"):
		e.tags.append("budget:heavy")
	return true


func _measure(n: Node, xf: Transform3D, acc: Array) -> void:
	var t: Transform3D = xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mesh: Mesh = (n as MeshInstance3D).mesh
		var b: AABB = t * mesh.get_aabb()
		if bool(acc[1]):
			acc[0] = (acc[0] as AABB).merge(b)
		else:
			acc[0] = b
			acc[1] = true
		var tris: int = 0
		for i: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(i)
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
				tris += (idx as PackedInt32Array).size() / 3
			else:
				tris += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		acc[2] = int(acc[2]) + tris
	for ch: Node in n.get_children():
		_measure(ch, t, acc)
