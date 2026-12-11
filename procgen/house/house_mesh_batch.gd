class_name HouseMeshBatch
extends RefCounted
## Accumule des quads et des boîtes par matériau, puis produit un ArrayMesh
## (une surface par matériau). Les UV sont projetées en mètres selon la normale :
## les matériaux du projet sont en triplanaire monde, les UV servent aux tangentes.
## Le calcul des tableaux (tangentes, indexation) peut se faire hors du thread principal :
## bake() est sans effet sur le moteur ; to_mesh() crée l'ArrayMesh (thread principal).
## commit_many() répartit bake() sur le WorkerThreadPool.

var _tools: Dictionary = {} ## Material -> SurfaceTool
var _order: Array[Material] = []
var _arrays: Array[Array] = []
var _baked: bool = false


func is_empty() -> bool:
	return _order.is_empty()


func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	if a.is_equal_approx(b) or a.is_equal_approx(d):
		return
	var st: SurfaceTool = _tool(mat)
	# Godot : face avant en sens horaire vue de devant.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp: Vector3 = b
		b = d
		d = tmp
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(_uv(v, n))
		st.add_vertex(v)


func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var st: SurfaceTool = _tool(mat)
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
	for v: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(_uv(v, n))
		st.add_vertex(v)


## Boîte alignée sur les axes, entre deux coins.
func box(mat: Material, lo: Vector3, hi: Vector3) -> void:
	var size: Vector3 = hi - lo
	if size.x <= 0.0001 or size.y <= 0.0001 or size.z <= 0.0001:
		return
	box_xf(mat, Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), size)


## Boîte quelconque : transform du centre et taille.
func box_xf(mat: Material, xf: Transform3D, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var c: Array[Vector3] = []
	for i: int in 8:
		var local := Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
		c.append(xf * local)
	var bx: Vector3 = xf.basis.x.normalized()
	var by: Vector3 = xf.basis.y.normalized()
	var bz: Vector3 = xf.basis.z.normalized()
	quad(mat, c[1], c[3], c[7], c[5], bx)
	quad(mat, c[0], c[4], c[6], c[2], -bx)
	quad(mat, c[2], c[6], c[7], c[3], by)
	quad(mat, c[0], c[1], c[5], c[4], -by)
	quad(mat, c[4], c[5], c[7], c[6], bz)
	quad(mat, c[0], c[2], c[3], c[1], -bz)


func commit() -> ArrayMesh:
	bake()
	return to_mesh()


## Tangentes et tableaux de chaque surface (sans toucher au moteur : sûr hors du thread principal).
func bake() -> void:
	if _baked:
		return
	_arrays.clear()
	for mat: Material in _order:
		var st: SurfaceTool = _tools[mat]
		st.index()
		st.generate_tangents()
		_arrays.append(st.commit_to_arrays())
	_tools.clear()
	_baked = true


## ArrayMesh des surfaces calculées par bake() (thread principal).
func to_mesh() -> ArrayMesh:
	bake()
	var mesh := ArrayMesh.new()
	for i: int in _order.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays[i])
		mesh.surface_set_material(i, _order[i])
	return mesh


## Calcule bake() de plusieurs lots en parallèle (WorkerThreadPool). Avec un contexte asynchrone,
## rend la main au moteur en attendant ; sinon attend sur place.
static func bake_many(batches: Array[HouseMeshBatch], ctx: HouseContext) -> void:
	var todo: Array[HouseMeshBatch] = []
	for b: HouseMeshBatch in batches:
		if not b.is_empty() and not b._baked:
			todo.append(b)
	if todo.is_empty():
		return
	var task: int = WorkerThreadPool.add_group_task(func(i: int) -> void: todo[i].bake(), todo.size(), -1, true, "Maison : maillages")
	while ctx != null and ctx.is_async() and not WorkerThreadPool.is_group_task_completed(task):
		await ctx.next_frame()
	WorkerThreadPool.wait_for_group_task_completion(task)


## Ajoute sous parent un MeshInstance3D du lot (rien s'il est vide). visible_end > 0 : distance
## d'affichage maximale (visibility range, coupure nette : la nuit la cache à cette distance).
static func add_instance(parent: Node3D, node_name: String, batch: HouseMeshBatch, shadows: bool, visible_end: float) -> MeshInstance3D:
	if batch.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = batch.to_mesh()
	# Murs, sols, toits : les deux faces projettent (une face vue de dos ne bloquerait pas la
	# lumière, qui passerait alors à travers une cloison, un plancher ou sous la maison).
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if visible_end > 0.0:
		mi.visibility_range_end = visible_end
		mi.visibility_range_end_margin = 4.0
	parent.add_child(mi)
	return mi


func _tool(mat: Material) -> SurfaceTool:
	if _tools.has(mat):
		return _tools[mat]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tools[mat] = st
	_order.append(mat)
	return st


static func _uv(v: Vector3, n: Vector3) -> Vector2:
	var an: Vector3 = n.abs()
	if an.y >= an.x and an.y >= an.z:
		return Vector2(v.x, v.z) * 0.5
	if an.x >= an.z:
		return Vector2(v.z, -v.y) * 0.5
	return Vector2(v.x, -v.y) * 0.5
