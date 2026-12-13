class_name PMMeshBuilder
extends RefCounted
## Primitives d'un PMBodySpec -> un ArrayMesh skinné unique (surface 0 peau, surface 1 yeux).
## Tableaux bruts (bien plus rapide que SurfaceTool en GDScript). Position de repos dans UV (x, y)
## et UV2.x, masque chair/kératine dans UV2.y : les motifs du shader ne glissent pas quand le corps
## bouge. COLOR.a = occlusion de cavité (1 = neutre ici ; convention : docs/monstres/PLAN.md, phase 3).

const Prim := PMBodySpec.Prim


class Buf:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()

	func add(pos: Vector3, normal: Vector3, color: Color, mask: float, b0: int, b1: int, w1: float) -> void:
		verts.append(pos)
		normals.append(normal)
		colors.append(Color(color.r, color.g, color.b, 1.0))
		uv.append(Vector2(pos.x, pos.y))
		uv2.append(Vector2(pos.z, mask))
		if b1 >= 0 and w1 > 0.0:
			bones.append_array([b0, b1, 0, 0])
			weights.append_array([1.0 - w1, w1, 0.0, 0.0])
		else:
			bones.append_array([b0, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])

	func tri(a: int, b: int, c: int) -> void:
		indices.append(a)
		indices.append(b)
		indices.append(c)

	func to_arrays() -> Array:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays


## Construit les tampons (peau, yeux) sans créer de ressource (tests, mesures).
static func build_buffers(spec: PMBodySpec) -> Array[Buf]:
	var skin := Buf.new()
	var eyes := Buf.new()
	for pr: Prim in spec.prims:
		var buf: Buf = eyes if pr.surface == 1 else skin
		if pr.type == Prim.Type.TUBE:
			_tube(buf, pr)
		else:
			_ellipsoid(buf, pr)
	return [skin, eyes]


static func build(spec: PMBodySpec) -> ArrayMesh:
	return from_buffers(build_buffers(spec))


## Maillage depuis des tampons déjà construits (utilisable sur un fil de travail).
static func from_buffers(bufs: Array[Buf]) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for buf: Buf in bufs:
		if buf.verts.is_empty():
			# Surface vide interdite : un triangle dégénéré garde l'indice de surface stable.
			buf.add(Vector3.ZERO, Vector3.UP, Color.BLACK, 0.0, 0, -1, 0.0)
			buf.add(Vector3.ZERO, Vector3.UP, Color.BLACK, 0.0, 0, -1, 0.0)
			buf.add(Vector3.ZERO, Vector3.UP, Color.BLACK, 0.0, 0, -1, 0.0)
			buf.tri(0, 1, 2)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, buf.to_arrays())
	return mesh


static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _tube(buf: Buf, pr: Prim) -> void:
	var pts: PackedVector3Array = pr.points
	var n: int = pts.size()
	if n < 2:
		return
	# Échantillons lissés le long du chemin.
	var pos := PackedVector3Array()
	var rad := PackedFloat32Array()
	var b_main := PackedInt32Array()
	var b_other := PackedInt32Array()
	var w_other := PackedFloat32Array()
	for k: int in n - 1:
		var last_seg: bool = k == n - 2
		var steps: int = pr.rings + (1 if last_seg else 0)
		for r: int in steps:
			var u: float = float(r) / float(pr.rings)
			var p0: Vector3 = pts[maxi(k - 1, 0)]
			var p3: Vector3 = pts[mini(k + 2, n - 1)]
			pos.append(_catmull(p0, pts[k], pts[k + 1], p3, u))
			rad.append(lerpf(pr.radii[k], pr.radii[k + 1], u))
			var main: int = pr.seg_bones[k]
			var other: int = -1
			var w: float = 0.0
			if u < 0.3 and k > 0 and pr.seg_bones[k - 1] != main:
				other = pr.seg_bones[k - 1]
				w = 0.5 * (1.0 - u / 0.3)
			elif u > 0.7 and not last_seg and pr.seg_bones[k + 1] != main:
				other = pr.seg_bones[k + 1]
				w = 0.5 * (u - 0.7) / 0.3
			b_main.append(main)
			b_other.append(other)
			w_other.append(w)
	var count: int = pos.size()
	var sides: int = pr.sides
	var start: int = buf.verts.size()
	var tangent: Vector3 = (pos[1] - pos[0]).normalized()
	var normal: Vector3 = pr.up - tangent * pr.up.dot(tangent)
	if normal.length_squared() < 1e-6:
		normal = Vector3.BACK - tangent * tangent.z
		if normal.length_squared() < 1e-6:
			normal = Vector3.RIGHT
	normal = normal.normalized()
	var tangents := PackedVector3Array()
	for i: int in count:
		var a: Vector3 = pos[maxi(i - 1, 0)]
		var b: Vector3 = pos[mini(i + 1, count - 1)]
		var t: Vector3 = (b - a)
		tangent = t.normalized() if t.length_squared() > 1e-10 else tangent
		tangents.append(tangent)
		# Transport parallèle : l'anneau ne vrille pas.
		normal = normal - tangent * normal.dot(tangent)
		normal = normal.normalized() if normal.length_squared() > 1e-8 else tangent.cross(Vector3.RIGHT).normalized()
		var binormal: Vector3 = tangent.cross(normal)
		var col: Color = pr.color_a.lerp(pr.color_b, float(i) / float(count - 1))
		for s: int in sides + 1:
			var theta: float = float(s) / float(sides) * TAU
			var cs: float = cos(theta)
			var sn: float = sin(theta)
			var off: Vector3 = (binormal * sn * pr.ellipse.x + normal * cs * pr.ellipse.y) * rad[i]
			var nrm: Vector3 = (binormal * sn / pr.ellipse.x + normal * cs / pr.ellipse.y).normalized()
			buf.add(pos[i] + off, nrm, col, pr.mask, b_main[i], b_other[i], w_other[i])
	for i: int in count - 1:
		for s: int in sides:
			var a2: int = start + i * (sides + 1) + s
			var b2: int = a2 + sides + 1
			buf.tri(a2, b2, a2 + 1)
			buf.tri(a2 + 1, b2, b2 + 1)
	if pr.cap_end and rad[count - 1] > 1e-4:
		var tip: int = buf.verts.size()
		buf.add(pos[count - 1] + tangents[count - 1] * rad[count - 1] * 0.6, tangents[count - 1], pr.color_b, pr.mask,
				b_main[count - 1], -1, 0.0)
		var last: int = start + (count - 1) * (sides + 1)
		for s: int in sides:
			buf.tri(last + s, tip, last + s + 1)
	if pr.cap_start and rad[0] > 1e-4:
		var tip0: int = buf.verts.size()
		buf.add(pos[0] - tangents[0] * rad[0] * 0.6, -tangents[0], pr.color_a, pr.mask, b_main[0], -1, 0.0)
		for s: int in sides:
			buf.tri(start + s + 1, tip0, start + s)


static func _ellipsoid(buf: Buf, pr: Prim) -> void:
	var center: Vector3 = pr.points[0]
	var axes: Basis = pr.axes
	var size: float = axes.get_scale().length()
	var rings: int = 5 if size < 0.05 else 8
	var sides: int = 8 if size < 0.05 else 14
	var normal_basis: Basis = axes.inverse().transposed()
	var bone: int = pr.seg_bones[0]
	var w: float = 0.5 if pr.blend_bone >= 0 else 0.0
	var start: int = buf.verts.size()
	for r: int in rings + 1:
		var phi: float = float(r) / float(rings) * PI
		for s: int in sides + 1:
			var theta: float = float(s) / float(sides) * TAU
			var unit := Vector3(sin(phi) * sin(theta), cos(phi), sin(phi) * cos(theta))
			buf.add(center + axes * unit, (normal_basis * unit).normalized(), pr.color_a, pr.mask, bone, pr.blend_bone, w)
	for r: int in rings:
		for s: int in sides:
			var a: int = start + r * (sides + 1) + s
			var b: int = a + sides + 1
			buf.tri(a, b, a + 1)
			buf.tri(a + 1, b, b + 1)
