class_name HouseWall
extends RefCounted
## Un mur d'un niveau, prêt à mailler : sa ligne (HousePlan.WallLine), ses ouvertures (portes,
## fenêtres, et trous de dégâts BREACH), et ses segments de revêtement par face.
## Repère du mur : u le long du mur (x si along_x, sinon z), p en travers (z ou x), y hauteur
## (repère de la maison). Faces : 0 = côté p0, 1 = côté p1.

var level: int = 0
var fp: FloorPlan
var line: HousePlan.WallLine
var openings: Array[HousePlan.Opening] = []
## Revêtement par face, le long du mur (voir WallSegment).
var segments: Array[WallSegment] = []


## Morceau de revêtement d'une face : de u0 à u1, pièce (id dans le niveau, -1 = dehors),
## matériau (null = celui de la palette pour la pièce ou la façade).
class WallSegment:
	var side: int = 0
	var u0: float = 0.0
	var u1: float = 0.0
	var room: int = -1
	var material: Material


func along_x() -> bool:
	return line.along_x


func exterior() -> bool:
	return line.exterior


## Coordonnée p de la face side.
func face_p(side: int) -> float:
	return line.p0 if side == 0 else line.p1


## Signe de la normale de la face side sur l'axe p.
static func face_sign(side: int) -> float:
	return -1.0 if side == 0 else 1.0


## Point local (repère de la maison) à partir de (le long du mur, en travers, hauteur).
func point(u: float, p: float, y: float) -> Vector3:
	return Vector3(u, y, p) if line.along_x else Vector3(p, y, u)


func plan_point(u: float, p: float) -> Vector2:
	return Vector2(u, p) if line.along_x else Vector2(p, u)


func u_axis() -> Vector3:
	return Vector3.RIGHT if line.along_x else Vector3.BACK


func p_axis() -> Vector3:
	return Vector3.BACK if line.along_x else Vector3.RIGHT


## Normale de la face side.
func normal(side: int) -> Vector3:
	return p_axis() * face_sign(side)


## Pièce (id dans le niveau) devant la face side à la position u, -1 si dehors.
func room_at(side: int, u: float) -> int:
	return fp.room_at(plan_point(u, face_p(side) + face_sign(side) * 0.05))


## Segment de la face side qui contient u (null si aucun).
func segment_at(side: int, u: float) -> WallSegment:
	for s: WallSegment in segments:
		if s.side == side and u >= s.u0 - 0.001 and u <= s.u1 + 0.001:
			return s
	return null


## Change le revêtement de la face side entre u0 et u1 (découpe les segments touchés).
func set_material(side: int, u0: float, u1: float, mat: Material) -> void:
	var next: Array[WallSegment] = []
	for s: WallSegment in segments:
		if s.side != side or s.u1 <= u0 or s.u0 >= u1:
			next.append(s)
			continue
		if s.u0 < u0:
			next.append(_seg(side, s.u0, u0, s.room, s.material))
		next.append(_seg(side, maxf(s.u0, u0), minf(s.u1, u1), s.room, mat))
		if s.u1 > u1:
			next.append(_seg(side, u1, s.u1, s.room, s.material))
	segments = next


## Trou de dégâts dans le mur : de u0 à u1, de y0 à y1 au-dessus du plancher du niveau.
## Le maillage et la collision du mur le respectent ; aucune huisserie n'y est posée.
func add_breach(u0: float, u1: float, y0: float, y1: float) -> HousePlan.Opening:
	var o := HousePlan.Opening.new()
	o.kind = HousePlan.Kind.BREACH
	o.level = level
	o.along_x = line.along_x
	o.line = line.line
	o.center = (u0 + u1) * 0.5
	o.width = u1 - u0
	o.bottom = y0
	o.top = y1
	o.outward = line.outward
	o.room_a = room_at(0, o.center)
	o.room_b = room_at(1, o.center)
	openings.append(o)
	return o


## Bords des segments (découpes du maillage).
func segment_cuts() -> Array[float]:
	var out: Array[float] = []
	for s: WallSegment in segments:
		out.append(s.u0)
		out.append(s.u1)
	return out


static func _seg(side: int, u0: float, u1: float, room: int, mat: Material) -> WallSegment:
	var s := WallSegment.new()
	s.side = side
	s.u0 = u0
	s.u1 = u1
	s.room = room
	s.material = mat
	return s


## Construit les segments par face d'après les pièces de part et d'autre.
func build_segments() -> void:
	segments.clear()
	for side: int in 2:
		var cuts: Array[float] = [line.a, line.b]
		for room: HousePlan.Room in fp.rooms:
			var r: Rect2 = room.rect
			for u: float in ([r.position.x, r.end.x] if line.along_x else [r.position.y, r.end.y]):
				if u > line.a + 0.001 and u < line.b - 0.001:
					cuts.append(u)
		cuts.sort()
		for i: int in cuts.size() - 1:
			if cuts[i + 1] - cuts[i] < 0.001:
				continue
			segments.append(_seg(side, cuts[i], cuts[i + 1], room_at(side, (cuts[i] + cuts[i + 1]) * 0.5), null))
