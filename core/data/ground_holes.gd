class_name GroundHoles
extends RefCounted
## Trous dans le sol du terrain : quadrilatères convexes du plan (x, z) monde, par exemple
## l'emprise d'un sous-sol. Le maillage, la collision et le navmesh du terrain les découpent
## exactement (les triangles sont recoupés le long des bords des trous).

var quads: Array[PackedVector2Array] = []
var boxes: Array[Rect2] = []


func is_empty() -> bool:
	return quads.is_empty()


## Ajoute un trou : quatre coins dans l'ordre (sens quelconque).
func add_quad(q: PackedVector2Array) -> void:
	quads.append(q)
	var box := Rect2(q[0], Vector2.ZERO)
	for p: Vector2 in q:
		box = box.expand(p)
	boxes.append(box)


func touches(r: Rect2) -> bool:
	for b: Rect2 in boxes:
		if b.intersects(r, true):
			return true
	return false


## Les seuls trous qui touchent r (pour découper toute une zone sans tester les autres).
func subset(r: Rect2) -> GroundHoles:
	var out := GroundHoles.new()
	for k: int in quads.size():
		if boxes[k].intersects(r, true):
			out.quads.append(quads[k])
			out.boxes.append(boxes[k])
	return out


## Le point (x, z) est-il dans un trou ?
func has_point(p: Vector2) -> bool:
	for k: int in quads.size():
		if boxes[k].has_point(p) and Geometry2D.is_point_in_polygon(p, quads[k]):
			return true
	return false


## Ajoute à out les triangles de (a, b, c) qui restent hors des trous, dans le même sens de
## rotation. Les sommets créés sur les bords gardent la hauteur du plan du triangle.
func cut_triangle(a: Vector3, b: Vector3, c: Vector3, out: PackedVector3Array) -> void:
	var tri_box := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z))
	# Cas courant (aucun trou proche) : le triangle tel quel, sans découpe.
	var near: bool = false
	for box: Rect2 in boxes:
		if box.intersects(tri_box):
			near = true
			break
	if not near:
		out.append(a)
		out.append(b)
		out.append(c)
		return
	var polys: Array[PackedVector3Array] = [PackedVector3Array([a, b, c])]
	for k: int in quads.size():
		if not boxes[k].intersects(tri_box):
			continue
		var next: Array[PackedVector3Array] = []
		for poly: PackedVector3Array in polys:
			next.append_array(_subtract(poly, quads[k]))
		polys = next
		if polys.is_empty():
			return
	for poly: PackedVector3Array in polys:
		for i: int in range(1, poly.size() - 1):
			out.append(poly[0])
			out.append(poly[i])
			out.append(poly[i + 1])


## Polygone convexe moins un quadrilatère convexe : morceaux convexes hors du quadrilatère.
static func _subtract(poly: PackedVector3Array, q: PackedVector2Array) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var area: float = 0.0
	for i: int in q.size():
		area += q[i].cross(q[(i + 1) % q.size()])
	var orient: float = signf(area)
	var rest: PackedVector3Array = poly
	for i: int in q.size():
		var p0: Vector2 = q[i]
		var p1: Vector2 = q[(i + 1) % q.size()]
		var outside: PackedVector3Array = _clip(rest, p0, p1, -orient)
		if _area(outside) > 1e-5:
			out.append(outside)
		rest = _clip(rest, p0, p1, orient)
		if rest.size() < 3:
			break
	return out


## Partie du polygone du côté keep (signe du produit vectoriel) de la droite (p0, p1).
static func _clip(poly: PackedVector3Array, p0: Vector2, p1: Vector2, keep: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var d: Vector2 = p1 - p0
	var n: int = poly.size()
	for i: int in n:
		var s: Vector3 = poly[i]
		var e: Vector3 = poly[(i + 1) % n]
		var ds: float = d.cross(Vector2(s.x, s.z) - p0) * keep
		var de: float = d.cross(Vector2(e.x, e.z) - p0) * keep
		if ds >= 0.0:
			out.append(s)
		if (ds >= 0.0) != (de >= 0.0):
			out.append(s.lerp(e, ds / (ds - de)))
	return out


static func _area(poly: PackedVector3Array) -> float:
	var a: float = 0.0
	for i: int in poly.size():
		var p: Vector3 = poly[i]
		var q: Vector3 = poly[(i + 1) % poly.size()]
		a += p.x * q.z - q.x * p.z
	return absf(a) * 0.5
