class_name HouseMeshCache
extends RefCounted
## Maillages partagés par toutes les maisons : les morceaux (Mesh + transformation) d'un modèle,
## extraits une fois de sa scène glTF. Le détail streamé les dessine en MeshInstance3D ou en
## MultiMesh (objets répétés) sans instancier de scène : moins de nœuds, pas de rechargement.

class Part:
	var mesh: Mesh
	## Transformation du morceau dans le repère d'ancrage du modèle (échelle comprise).
	var xf := Transform3D.IDENTITY


static var _parts: Dictionary = {} ## clé -> Array[Part]


## Morceaux de la scène path (filtrée par parts, voir AssetEntry.keep_parts), placés par root_xf.
static func parts(key: StringName, path: String, filter: PackedStringArray, root_xf: Transform3D) -> Array[Part]:
	if _parts.has(key):
		return _parts[key]
	var out: Array[Part] = []
	var scene: PackedScene = load(path) as PackedScene
	if scene != null:
		var inst: Node = scene.instantiate()
		AssetEntry.keep_parts(inst, filter)
		_collect(inst, root_xf, out)
		inst.free()
	_parts[key] = out
	return out


## Enregistre des morceaux faits à la main (modèle procédural).
static func register(key: StringName, list: Array[Part]) -> void:
	_parts[key] = list


static func has(key: StringName) -> bool:
	return _parts.has(key)


static func _collect(node: Node, xf: Transform3D, out: Array[Part]) -> void:
	for child: Node in node.get_children():
		if not child is Node3D:
			continue
		var cx: Transform3D = xf * (child as Node3D).transform
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			if mi.mesh != null:
				var p := Part.new()
				p.mesh = _with_overrides(mi)
				p.xf = cx
				out.append(p)
		_collect(child, cx, out)


## Maillage avec les matériaux surchargés du nœud recopiés dans ses surfaces (un MultiMesh n'a
## pas de surcharge par surface).
static func _with_overrides(mi: MeshInstance3D) -> Mesh:
	var any: bool = mi.material_override != null
	for i: int in mi.mesh.get_surface_count():
		if mi.get_surface_override_material(i) != null:
			any = true
	if not any:
		return mi.mesh
	var m: Mesh = mi.mesh.duplicate() as Mesh
	for i: int in m.get_surface_count():
		var mat: Material = mi.material_override if mi.material_override != null else mi.get_surface_override_material(i)
		if mat != null:
			m.surface_set_material(i, mat)
	return m


## Dessine sous parent les instances (repère de parent) d'un modèle : un MultiMeshInstance3D par
## morceau s'il y a plusieurs instances, sinon des MeshInstance3D. Renvoie le nombre de nœuds créés.
static func draw(parent: Node3D, node_name: String, list: Array[Part], xfs: Array[Transform3D], visible_end: float) -> int:
	var made: int = 0
	for k: int in list.size():
		var part: Part = list[k]
		if xfs.size() >= 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part.mesh
			mm.instance_count = xfs.size()
			for i: int in xfs.size():
				mm.set_instance_transform(i, xfs[i] * part.xf)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d" % [node_name, k]
			mmi.multimesh = mm
			_range(mmi, visible_end)
			parent.add_child(mmi)
			made += 1
		else:
			for i: int in xfs.size():
				var mi := MeshInstance3D.new()
				mi.name = "%s_%d" % [node_name, k]
				mi.mesh = part.mesh
				mi.transform = xfs[i] * part.xf
				_range(mi, visible_end)
				parent.add_child(mi)
				made += 1
	return made


static func _range(gi: GeometryInstance3D, visible_end: float) -> void:
	if visible_end <= 0.0:
		return
	gi.visibility_range_end = visible_end
	gi.visibility_range_end_margin = 4.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
