class_name RectOps
extends RefCounted
## Opérations sur des ensembles de rectangles alignés (régions de sol, de plafond, de toit
## percées de trous) : soustraction, intersection, aire.

const EPS := 0.001


## rects privés de hole : chaque rectangle touché est découpé en bandes (au plus quatre).
static func subtract(rects: Array[Rect2], hole: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r: Rect2 in rects:
		var c: Rect2 = r.intersection(hole)
		if c.size.x <= EPS or c.size.y <= EPS:
			out.append(r)
			continue
		if c.position.y - r.position.y > EPS:
			out.append(Rect2(r.position.x, r.position.y, r.size.x, c.position.y - r.position.y))
		if r.end.y - c.end.y > EPS:
			out.append(Rect2(r.position.x, c.end.y, r.size.x, r.end.y - c.end.y))
		if c.position.x - r.position.x > EPS:
			out.append(Rect2(r.position.x, c.position.y, c.position.x - r.position.x, c.size.y))
		if r.end.x - c.end.x > EPS:
			out.append(Rect2(c.end.x, c.position.y, r.end.x - c.end.x, c.size.y))
	return out


static func subtract_all(rects: Array[Rect2], holes: Array[Rect2]) -> Array[Rect2]:
	var out: Array[Rect2] = rects.duplicate()
	for h: Rect2 in holes:
		out = subtract(out, h)
	return out


static func area(rects: Array[Rect2]) -> float:
	var a: float = 0.0
	for r: Rect2 in rects:
		a += r.get_area()
	return a


static func has_point(rects: Array[Rect2], p: Vector2) -> bool:
	for r: Rect2 in rects:
		if r.has_point(p):
			return true
	return false


static func intersects(rects: Array[Rect2], q: Rect2) -> bool:
	for r: Rect2 in rects:
		if r.intersects(q):
			return true
	return false
