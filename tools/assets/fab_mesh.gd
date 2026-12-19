extends RefCounted
## Maillage d'un asset Fab : chargement FBX / glTF hors projet, choix du LOD (le plus détaillé sous
## le budget de triangles), échelle en mètres, matériau d'attente nommé (remplacé à l'import par le
## .tres du projet via le .import), export glTF (+ .bin) et réglages d'import.

const Scan := preload("res://tools/assets/fab_scan.gd")
## Budget de triangles du LOD gardé, par type d'asset.
const BUDGET: Dictionary[String, int] = {"object": 50000, "plant": 30000}
## Au-delà de cette dimension (m), un objet est supposé modélisé en centimètres.
const CM_SUSPECT := 20.0


## Charge un FBX / glTF / glb (chemin absolu) en arbre de nœuds (null si échec).
static func load_scene(path: String, log: Array[String]) -> Node:
	var doc: GLTFDocument = FBXDocument.new() if path.get_extension().to_lower() == "fbx" else GLTFDocument.new()
	var st: GLTFState = FBXState.new() if doc is FBXDocument else GLTFState.new()
	st.handle_binary_image = GLTFState.HANDLE_BINARY_DISCARD_TEXTURES  # textures refaites à part
	var err: Error = doc.append_from_file(path, st)
	if err != OK:
		log.append("lecture impossible (%s) : %s" % [error_string(err), path])
		return null
	return doc.generate_scene(st)


## Variantes de LOD disponibles : [{file, node_lod, lod, tris}] triées du plus au moins détaillé.
static func options(meshes: Array[Dictionary], log: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in meshes:
		if int(m["lod"]) == -2 and meshes.size() > 1:
			continue  # maillage haute définition brut (souvent des millions de triangles)
		var root: Node = load_scene(String(m["path"]), log)
		if root == null:
			continue
		var by_level: Dictionary[int, int] = {}
		for n: Node in mesh_nodes(root):
			var lvl: int = node_lod(n, root)
			by_level[lvl] = by_level.get(lvl, 0) + triangles(n)
		var levels: Array[int] = []
		for k: int in by_level.keys():
			if k >= 0:
				levels.append(k)
		if levels.is_empty():
			out.append({"file": m["path"], "node_lod": -1, "lod": m["lod"], "tris": by_level.get(-1, 0)})
		for lvl: int in levels:
			out.append({"file": m["path"], "node_lod": lvl, "lod": lvl, "tris": by_level[lvl] + by_level.get(-1, 0)})
		root.free()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tris"]) > int(b["tris"]))
	return out


## Index de l'option gardée : la plus détaillée sous le budget, sinon la plus légère.
static func choose(opts: Array[Dictionary], type: String) -> int:
	var budget: int = BUDGET.get(type, 50000)
	for i: int in opts.size():
		if int(opts[i]["tris"]) <= budget:
			return i
	return opts.size() - 1


## Charge l'option et ne garde que les maillages de son LOD.
static func build(opt: Dictionary, log: Array[String]) -> Node3D:
	var root: Node = load_scene(String(opt["file"]), log)
	if root == null or not root is Node3D:
		if root != null:
			root.free()
		return null
	var want: int = int(opt["node_lod"])
	if want >= 0:
		for n: Node in mesh_nodes(root):
			var lvl: int = node_lod(n, root)
			if lvl >= 0 and lvl != want:
				n.get_parent().remove_child(n)
				n.free()
	return root


## [AABB, triangles] de l'arbre, dans le repère de la racine.
static func measure(root: Node3D) -> Array:
	var box := AABB()
	var first: bool = true
	var tris: int = 0
	for n: Node in mesh_nodes(root):
		var xf: Transform3D = _to_root(n as Node3D, root)
		var local: AABB = _local_aabb(n)
		var b: AABB = xf * local
		box = b if first else box.merge(b)
		first = false
		tris += triangles(n)
	return [box, tris]


## Échelle à appliquer : forcée (> 0), sinon 0,01 si l'objet paraît en centimètres.
static func auto_scale(box: AABB, forced: float, log: Array[String]) -> float:
	if forced > 0.0:
		return forced
	var big: float = box.size[box.size.max_axis_index()]
	if big > CM_SUSPECT:
		log.append("dimension max %.1f : supposé en cm, échelle 0,01 (forcer avec --scale)" % big)
		return 0.01
	return 1.0


## Remplace les matériaux par un matériau d'attente nommé, applique l'échelle et écrit le glTF.
static func export_gltf(root: Node3D, scale: float, out_path: String, mat_name: String) -> Error:
	var ph := StandardMaterial3D.new()
	ph.resource_name = mat_name
	for n: Node in mesh_nodes(root):
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			mi.material_override = null
			for i: int in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, null)
				mi.mesh.surface_set_material(i, ph)
		elif n is ImporterMeshInstance3D:
			var im: ImporterMesh = (n as ImporterMeshInstance3D).mesh
			for i: int in im.get_surface_count():
				im.set_surface_material(i, ph)
	root.scale *= scale
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err: Error = doc.append_from_scene(root, st)
	if err == OK:
		err = doc.write_to_filesystem(st, ProjectSettings.globalize_path(out_path))
	return err


## Écrit le .import du glTF : échelle 1, LOD auto, ombres, et matériau externe .tres.
static func write_import(gltf_path: String, mat_name: String, mat_path: String) -> void:
	var t: String = "[remap]\n\nimporter=\"scene\"\nimporter_version=1\ntype=\"PackedScene\"\n\n[params]\n\n"
	t += "nodes/root_type=\"\"\nnodes/root_name=\"\"\nnodes/apply_root_scale=true\nnodes/root_scale=1.0\n"
	t += "nodes/import_as_skeleton_bones=false\nmeshes/ensure_tangents=true\nmeshes/generate_lods=true\n"
	t += "meshes/create_shadow_meshes=true\nmeshes/light_baking=1\nmeshes/lightmap_texel_size=0.2\n"
	t += "meshes/force_disable_compression=false\nanimation/import=false\nimport_script/path=\"\"\n"
	t += "materials/extract=0\n"
	t += "_subresources={\n\"materials\": {\n\"%s\": {\n\"use_external/enabled\": true,\n" % mat_name
	t += "\"use_external/path\": \"%s\"\n}\n}\n}\n" % mat_path
	t += "gltf/naming_version=2\ngltf/embedded_image_handling=1\n"
	var fa := FileAccess.open(gltf_path + ".import", FileAccess.WRITE)
	fa.store_string(t)
	fa.close()


static func mesh_nodes(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	out.append_array(root.find_children("*", "MeshInstance3D", true, false))
	out.append_array(root.find_children("*", "ImporterMeshInstance3D", true, false))
	if root is MeshInstance3D or root is ImporterMeshInstance3D:
		out.append(root)
	return out


## LOD lu dans le nom du nœud ou d'un parent (-1 si aucun).
static func node_lod(n: Node, root: Node) -> int:
	var cur: Node = n
	while cur != null:
		var l: int = Scan.lod_of(String(cur.name))
		if l >= 0:
			return l
		if cur == root:
			break
		cur = cur.get_parent()
	return -1


static func triangles(n: Node) -> int:
	var count: int = 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		for i: int in m.get_surface_count():
			count += _tri_count(m.surface_get_arrays(i))
	elif n is ImporterMeshInstance3D and (n as ImporterMeshInstance3D).mesh != null:
		var im: ImporterMesh = (n as ImporterMeshInstance3D).mesh
		for i: int in im.get_surface_count():
			count += _tri_count(im.get_surface_arrays(i))
	return count


static func _tri_count(arrays: Array) -> int:
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
		return (idx as PackedInt32Array).size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


static func _local_aabb(n: Node) -> AABB:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh.get_aabb()
	if n is ImporterMeshInstance3D and (n as ImporterMeshInstance3D).mesh != null:
		var im: ImporterMesh = (n as ImporterMeshInstance3D).mesh
		var box := AABB()
		for i: int in im.get_surface_count():
			var v: PackedVector3Array = im.get_surface_arrays(i)[Mesh.ARRAY_VERTEX]
			for p: Vector3 in v:
				box = AABB(p, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(p)
		return box
	return AABB()


static func _to_root(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	if root is Node3D:
		xf = (root as Node3D).transform * xf
	return xf
