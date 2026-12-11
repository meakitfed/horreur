class_name DecorMerge
extends RefCounted
## Fusion de maillages procéduraux du décor (peu de sommets) en un seul ArrayMesh, une surface
## par matériau : les instances (transformations) de chaque clé sont recopiées, sommets, normales,
## tangentes et UV transformés. Tableaux de sommets de chaque clé mis en cache (arrays_of).

## Une surface source : tableaux et matériau, dans le repère d'ancrage de la clé.
class Src:
	var verts: PackedVector3Array
	var normals: PackedVector3Array
	var tangents: PackedFloat32Array
	var uvs: PackedVector2Array
	var index: PackedInt32Array
	var material: Material


class Acc:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()


static var _cache: Dictionary = {}

var _acc: Dictionary = {} ## Material -> Acc
var _order: Array[Material] = []


## Surfaces d'une clé procédurale (morceaux déjà placés dans le repère d'ancrage).
static func arrays_of(key: StringName) -> Array[Src]:
	if _cache.has(key):
		return _cache[key]
	var out: Array[Src] = []
	for part: HouseMeshCache.Part in DecorMeshes.parts(key):
		var mesh: Mesh = part.mesh
		for si: int in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(si)
			var s := Src.new()
			s.material = mesh.surface_get_material(si)
			if s.material == null and mesh is PrimitiveMesh:
				s.material = (mesh as PrimitiveMesh).material
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
			s.uvs = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			s.index = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var nb: Basis = part.xf.basis.inverse().transposed()
			s.verts.resize(v.size())
			s.normals.resize(v.size())
			for i: int in v.size():
				s.verts[i] = part.xf * v[i]
				s.normals[i] = (nb * n[i]).normalized() if i < n.size() else Vector3.UP
			if tg.size() == v.size() * 4:
				s.tangents.resize(tg.size())
				for i: int in v.size():
					var t3: Vector3 = (part.xf.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized()
					s.tangents[i * 4] = t3.x
					s.tangents[i * 4 + 1] = t3.y
					s.tangents[i * 4 + 2] = t3.z
					s.tangents[i * 4 + 3] = tg[i * 4 + 3]
			if s.uvs.size() != v.size():
				s.uvs.resize(v.size())
			out.append(s)
	_cache[key] = out
	return out


## Ajoute les instances d'une clé.
func add(key: StringName, xfs: Array[Transform3D]) -> void:
	for s: Src in arrays_of(key):
		var a: Acc = _acc_for(s.material)
		var has_t: bool = not s.tangents.is_empty()
		for xf: Transform3D in xfs:
			var base: int = a.verts.size()
			var nb: Basis = xf.basis.inverse().transposed()
			for i: int in s.verts.size():
				a.verts.append(xf * s.verts[i])
				a.normals.append((nb * s.normals[i]).normalized())
				a.uvs.append(s.uvs[i])
				if has_t:
					var t3: Vector3 = (xf.basis * Vector3(s.tangents[i * 4], s.tangents[i * 4 + 1], s.tangents[i * 4 + 2])).normalized()
					a.tangents.append_array([t3.x, t3.y, t3.z, s.tangents[i * 4 + 3]])
				else:
					a.tangents.append_array([1.0, 0.0, 0.0, 1.0])
			if s.index.is_empty():
				for i: int in s.verts.size():
					a.index.append(base + i)
			else:
				for i: int in s.index:
					a.index.append(base + i)


func _acc_for(m: Material) -> Acc:
	if not _acc.has(m):
		_acc[m] = Acc.new()
		_order.append(m)
	return _acc[m]


## MeshInstance3D du maillage fusionné sous parent (rien s'il est vide).
func instance(parent: Node3D, node_name: String, shadows: bool, visible_end: float) -> MeshInstance3D:
	if _order.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for m: Material in _order:
		var a: Acc = _acc[m]
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = a.verts
		arr[Mesh.ARRAY_NORMAL] = a.normals
		arr[Mesh.ARRAY_TANGENT] = a.tangents
		arr[Mesh.ARRAY_TEX_UV] = a.uvs
		arr[Mesh.ARRAY_INDEX] = a.index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if visible_end > 0.0:
		mi.visibility_range_end = visible_end
		mi.visibility_range_end_margin = 4.0
	parent.add_child(mi)
	return mi
