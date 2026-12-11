class_name OpeningMerge
extends RefCounted
## Fusion du détail des ouvertures (huisseries, chambranles, fenêtres...) : un maillage par plage
## de visibilité, une surface par matériau, au lieu d'un nœud par variante. Les tableaux des
## maillages sources sont lus une fois par maillage sur le thread principal ; la mise bout à bout
## (transformation des sommets) se fait sur les threads de travail, un lot par (plage, matériau).
## Même résultat que SurfaceTool.append_from (attributs absents d'une pièce : valeurs par défaut).

## Attributs recopiés ; les autres (os, canaux libres) ne servent pas aux ouvertures.
const KEPT: Array[int] = [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
		Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]


## Un lot à fusionner : pièces (tableaux d'une surface + transformation) d'un même matériau.
class Job:
	var material: Material
	var pieces: Array[Array] = [] ## [Array (tableaux de surface), Transform3D]
	var result: Array = []

	func run() -> void:
		var has: Dictionary = {}
		for p: Array in pieces:
			var arr: Array = p[0]
			for a: int in KEPT:
				if arr[a] != null:
					has[a] = true
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var colors := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var index := PackedInt32Array()
		var base: int = 0
		for p: Array in pieces:
			var arr: Array = p[0]
			var xf: Transform3D = p[1]
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: int = v.size()
			verts.append_array(xf * v)
			if has.has(Mesh.ARRAY_NORMAL):
				normals.append_array(_normals(arr[Mesh.ARRAY_NORMAL], xf.basis, n))
			if has.has(Mesh.ARRAY_TANGENT):
				tangents.append_array(_tangents(arr[Mesh.ARRAY_TANGENT], xf.basis, n))
			if has.has(Mesh.ARRAY_COLOR):
				colors.append_array(arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else _filled_colors(n))
			if has.has(Mesh.ARRAY_TEX_UV):
				uv.append_array(arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else _filled_uv(n))
			if has.has(Mesh.ARRAY_TEX_UV2):
				uv2.append_array(arr[Mesh.ARRAY_TEX_UV2] if arr[Mesh.ARRAY_TEX_UV2] != null else _filled_uv(n))
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			if idx != null:
				for k: int in (idx as PackedInt32Array):
					index.append(k + base)
			else:
				for k: int in n:
					index.append(k + base)
			base += n
		result.resize(Mesh.ARRAY_MAX)
		result[Mesh.ARRAY_VERTEX] = verts
		if has.has(Mesh.ARRAY_NORMAL):
			result[Mesh.ARRAY_NORMAL] = normals
		if has.has(Mesh.ARRAY_TANGENT):
			result[Mesh.ARRAY_TANGENT] = tangents
		if has.has(Mesh.ARRAY_COLOR):
			result[Mesh.ARRAY_COLOR] = colors
		if has.has(Mesh.ARRAY_TEX_UV):
			result[Mesh.ARRAY_TEX_UV] = uv
		if has.has(Mesh.ARRAY_TEX_UV2):
			result[Mesh.ARRAY_TEX_UV2] = uv2
		result[Mesh.ARRAY_INDEX] = index

	static func _normals(src: Variant, b: Basis, n: int) -> PackedVector3Array:
		if src != null:
			return Transform3D(b, Vector3.ZERO) * (src as PackedVector3Array)
		var out := PackedVector3Array()
		out.resize(n)
		return out

	static func _tangents(src: Variant, b: Basis, n: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(n * 4)
		if src != null:
			var s: PackedFloat32Array = src
			for i: int in n:
				var t: Vector3 = b * Vector3(s[i * 4], s[i * 4 + 1], s[i * 4 + 2])
				out[i * 4] = t.x
				out[i * 4 + 1] = t.y
				out[i * 4 + 2] = t.z
				out[i * 4 + 3] = s[i * 4 + 3]
		return out

	static func _filled_colors(n: int) -> PackedColorArray:
		var out := PackedColorArray()
		out.resize(n)
		out.fill(Color(0.0, 0.0, 0.0, 0.0))
		return out

	static func _filled_uv(n: int) -> PackedVector2Array:
		var out := PackedVector2Array()
		out.resize(n)
		return out


## items : clé -> [Mesh, Array[Transform3D], fin de visibilité, ombres] (DrawList des ouvertures).
## set_range(gi, fin, début) règle la plage de visibilité d'un nœud créé.
static func merge(ctx: HouseContext, items: Dictionary, out: Node3D, set_range: Callable) -> void:
	var groups: Dictionary = {} ## "fin|ombres" -> [Dictionary Material -> Job, Array[Job], fin, ombres]
	var n: int = 0
	for key: String in items:
		var it: Array = items[key]
		var mesh: Mesh = it[0]
		var xfs: Array[Transform3D] = it[1]
		var gk: String = "%.1f|%s" % [it[2], it[3]]
		if not groups.has(gk):
			groups[gk] = [{}, [] as Array[Job], it[2], it[3]]
		var g: Array = groups[gk]
		var jobs: Dictionary = g[0]
		for si: int in mesh.get_surface_count():
			var mat: Material = mesh.surface_get_material(si)
			if not jobs.has(mat):
				var job := Job.new()
				job.material = mat
				jobs[mat] = job
				(g[1] as Array[Job]).append(job)
			var arrays: Array = mesh.surface_get_arrays(si)
			for xf: Transform3D in xfs:
				(jobs[mat] as Job).pieces.append([arrays, xf])
		n += 1
		if n % 6 == 0:
			await ctx.step()
	var all: Array[Job] = []
	for gk: String in groups:
		all.append_array(groups[gk][1] as Array[Job])
	if all.is_empty():
		return
	var task: int = WorkerThreadPool.add_group_task(func(i: int) -> void: all[i].run(), all.size(), -1, true, "Maison : fusion des ouvertures")
	while ctx.is_async() and not WorkerThreadPool.is_group_task_completed(task):
		await ctx.wait_task()
	WorkerThreadPool.wait_for_group_task_completion(task)
	var k: int = 0
	for gk: String in groups:
		var g: Array = groups[gk]
		var am := ArrayMesh.new()
		for job: Job in (g[1] as Array[Job]):
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job.result)
			am.surface_set_material(am.get_surface_count() - 1, job.material)
		var mi := MeshInstance3D.new()
		mi.name = "Merged%d" % k
		mi.mesh = am
		if not g[3]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		set_range.call(mi, g[2], 0.0)
		out.add_child(mi)
		k += 1
		await ctx.step()
