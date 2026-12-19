class_name UndergroundMesher
extends RefCounted
## Volumes (UndergroundShapes.Solid) -> collisions (BoxShape3D pour les boîtes alignées, sinon
## ConvexPolygonShape3D) et maillage (six faces par volume, normales vers l'extérieur ; UV
## triplanaires dans le matériau).


## Ajoute les collisions des volumes sous body (repère du réseau).
static func add_collisions(body: StaticBody3D, solids: Array[UndergroundShapes.Solid]) -> void:
	for s: UndergroundShapes.Solid in solids:
		var cs := CollisionShape3D.new()
		if s.box:
			var lo: Vector3 = s.pts[0]
			var hi: Vector3 = s.pts[0]
			for p: Vector3 in s.pts:
				lo = lo.min(p)
				hi = hi.max(p)
			var b := BoxShape3D.new()
			b.size = hi - lo
			cs.shape = b
			cs.position = (lo + hi) * 0.5
		else:
			var h := ConvexPolygonShape3D.new()
			h.points = s.pts
			cs.shape = h
		body.add_child(cs)


## Ajoute les faces des volumes à st (SurfaceTool commencé en triangles).
static func add_faces(st: SurfaceTool, solids: Array[UndergroundShapes.Solid]) -> void:
	for s: UndergroundShapes.Solid in solids:
		var c := Vector3.ZERO
		for p: Vector3 in s.pts:
			c += p
		c /= 8.0
		var quads: Array[PackedInt32Array] = [PackedInt32Array([0, 1, 2, 3]), PackedInt32Array([4, 5, 6, 7])]
		for i: int in 4:
			var j: int = (i + 1) % 4
			quads.append(PackedInt32Array([i, j, j + 4, i + 4]))
		for q: PackedInt32Array in quads:
			_quad(st, s.pts[q[0]], s.pts[q[1]], s.pts[q[2]], s.pts[q[3]], c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3) -> void:
	var mid: Vector3 = (a + b + c + d) * 0.25
	var out: Vector3 = mid - center
	# Sens horaire vu de l'extérieur (faces avant de Godot) : normale = (a - c) x (a - b).
	var n: Vector3 = (a - c).cross(a - b)
	if n.length_squared() < 1e-10:
		n = (a - d).cross(a - c)
	if n.dot(out) < 0.0:
		var t: Vector3 = b
		b = d
		d = t
		n = -n
	n = n.normalized()
	st.set_normal(n)
	for p: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(p)


## Maillage d'un groupe de volumes avec un matériau (null si vide).
static func mesh(solids: Array[UndergroundShapes.Solid], mat: Material) -> ArrayMesh:
	if solids.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_faces(st, solids)
	st.set_material(mat)
	return st.commit()
