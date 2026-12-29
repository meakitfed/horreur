class_name UndergroundZones
extends RefCounted
## Découpe un réseau en zones (UndergroundZone) : une par salle, par escalier de cave, par
## entrée (descente + tranchée), par croisement, et des tronçons de galerie d'au plus SEG_MAX
## cases. Points d'ancrage trouvés en marchant dans le champ (UndergroundField) jusqu'à la
## surface : sol, plafond, parois à hauteur d'homme (avec leur normale).

## Débord toléré d'un point de paroi hors de sa case (relief des parois, m).
const WALL_SLACK := 0.8
## Longueur maximale d'un tronçon de galerie (cases).
const SEG_MAX := 4
## Hauteur des ancrages de paroi au-dessus du sol (m).
const WALL_Y := 1.5
## Marche dans le champ : pas, portée, raffinements.
const MARCH_STEP := 0.1
const MARCH_MAX := 7.0
const REFINE := 6
## Demi-largeur du puits d'escalier (moitié de UndergroundTuning.hatch_width par défaut).
const STAIR_HW := 0.65

var net: UndergroundNetwork
var field: UndergroundField
var _xf: Transform3D
var _zone_of: Dictionary[Vector2i, int] = {}


func _init(p_net: UndergroundNetwork, p_field: UndergroundField) -> void:
	net = p_net
	field = p_field
	_xf = net.transform()


## Zones du réseau, numérotées à partir de first_id.
func build(first_id: int) -> Array[UndergroundZone]:
	var groups: Array[Array] = []
	var kinds: Array[StringName] = []
	var types: Array[StringName] = []
	for r: UndergroundNetwork.Room in net.rooms:
		_add_group(groups, kinds, types, r.cells, &"room", r.type)
	for l: UndergroundNetwork.Link in net.links:
		_add_group(groups, kinds, types, l.cells, &"stair", &"")
	var keys: Array[Vector2i] = UndergroundLayout.sorted_keys(net)
	for at: Vector2i in keys:
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if _zone_of.has(at):
			continue
		if c.role == UndergroundNetwork.Role.ENTRANCE or c.role == UndergroundNetwork.Role.TRENCH:
			_add_group(groups, kinds, types, _flood(at, func(b: UndergroundNetwork.Cell) -> bool:
				return b.role == UndergroundNetwork.Role.ENTRANCE or b.role == UndergroundNetwork.Role.TRENCH, 99), &"entrance", &"")
		elif c.role == UndergroundNetwork.Role.GALLERY and not c.room and c.open_count() >= 3:
			_add_group(groups, kinds, types, [at], &"junction", &"")
	for at: Vector2i in keys:
		if _zone_of.has(at):
			continue
		var cells: Array[Vector2i] = _flood(at, func(b: UndergroundNetwork.Cell) -> bool:
			return b.role == UndergroundNetwork.Role.GALLERY and not b.room and b.open_count() < 3, SEG_MAX)
		var dead: bool = false
		for b: Vector2i in cells:
			if net.get_cell(b).open_count() == 1:
				dead = true
		_add_group(groups, kinds, types, cells, &"dead_end" if dead else &"gallery", &"")
	var out: Array[UndergroundZone] = []
	for k: int in groups.size():
		var z := UndergroundZone.new()
		z.id = first_id + k
		z.network = net.id
		z.kind = kinds[k]
		z.room_type = types[k]
		z.cells.assign(groups[k])
		if z.kind == &"stair":
			_stair_anchors(z)
		else:
			_anchors(z)
		out.append(z)
	for k: int in groups.size():
		var nb: Dictionary[int, bool] = {}
		for at: Vector2i in out[k].cells:
			var c: UndergroundNetwork.Cell = net.get_cell(at)
			for s: int in 4:
				var b: Vector2i = at + UndergroundNetwork.DIRS[s]
				if c.mask & (1 << s) and _zone_of.has(b) and _zone_of[b] != k:
					nb[_zone_of[b]] = true
		var ids: Array[int] = nb.keys()
		ids.sort()
		for i: int in ids:
			out[k].neighbors.append(first_id + i)
	return out


func _add_group(groups: Array[Array], kinds: Array[StringName], types: Array[StringName], cells: Array, kind: StringName, type: StringName) -> void:
	var k: int = groups.size()
	var list: Array[Vector2i] = []
	for at: Vector2i in cells:
		list.append(at)
		_zone_of[at] = k
	groups.append(list)
	kinds.append(kind)
	types.append(type)


## Cases reliées depuis start qui vérifient ok, sans zone, au plus limit (ordre de parcours).
func _flood(start: Vector2i, ok: Callable, limit: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [start]
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var i: int = 0
	while i < out.size() and out.size() < limit:
		var c: UndergroundNetwork.Cell = net.get_cell(out[i])
		i += 1
		for s: int in 4:
			var b: Vector2i = c.at + UndergroundNetwork.DIRS[s]
			var cb: UndergroundNetwork.Cell = net.get_cell(b)
			if c.mask & (1 << s) == 0 or cb == null or seen.has(b) or _zone_of.has(b) or not bool(ok.call(cb)):
				continue
			seen[b] = true
			out.append(b)
			if out.size() >= limit:
				break
	return out


func _world(p: Vector3) -> Vector3:
	return _xf * p


func _anchors(z: UndergroundZone) -> void:
	var box := AABB()
	var first: bool = true
	var hsum: float = 0.0
	for at: Vector2i in z.cells:
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		var center: Vector2 = net.cell_center(at)
		var q: Vector2 = field.walk_point(c)
		var fy: float = field.floor_at(c, q)
		var p := Vector3(center.x + q.x, fy, center.y + q.y)
		z.floor_points.append(_world(p))
		var top: Vector3 = _march(p + Vector3.UP * 0.8, Vector3.UP)
		if c.role == UndergroundNetwork.Role.TRENCH or c.shaft > 0.0:
			top = p + Vector3.UP * (c.ground_top - fy)
		z.ceiling_points.append(_world(top))
		hsum += top.y - fy
		# Parois : perpendiculaires au passage, et vers les côtés fermés.
		var dirs: Array[Vector2] = []
		for s: int in 4:
			if c.mask & (1 << s) == 0:
				dirs.append(Vector2(UndergroundNetwork.DIRS[s]))
		if dirs.is_empty():
			dirs = [Vector2(1, 1).normalized(), Vector2(-1, -1).normalized()]
		var eye: Vector3 = p + Vector3.UP * WALL_Y
		for d: Vector2 in dirs:
			var hit: Vector3 = _march(eye, Vector3(d.x, 0.0, d.y))
			if hit.distance_to(eye) >= MARCH_MAX - 0.01:
				continue
			# Paroi trouvée hors de la case (passage vers une autre) : pas une paroi de la zone.
			if absf(hit.x - center.x) > net.cell * 0.5 + WALL_SLACK or absf(hit.z - center.y) > net.cell * 0.5 + WALL_SLACK:
				continue
			z.wall_points.append(_world(hit))
			z.wall_normals.append(_xf.basis * _normal(hit))
		var half: float = net.cell * 0.5
		# Les quatre coins : le réseau est tourné (yaw), deux coins opposés ne bornent pas la case.
		for k: Vector2 in [Vector2(-half, -half), Vector2(half, -half), Vector2(-half, half), Vector2(half, half)]:
			var w: Vector3 = _world(Vector3(center.x + k.x, fy - 0.2, center.y + k.y))
			var w2: Vector3 = _world(Vector3(center.x + k.x, top.y + 0.3, center.y + k.y))
			for pt: Vector3 in [w, w2]:
				box = AABB(pt, Vector3.ZERO) if first else box.expand(pt)
				first = false
	z.bounds = box
	z.height = hsum / maxf(z.cells.size(), 1)
	z.center = z.floor_points[z.floor_points.size() / 2]


## Escalier : points le long de la descente, plafond à la hauteur libre, parois des deux côtés.
func _stair_anchors(z: UndergroundZone) -> void:
	for l: UndergroundNetwork.Link in net.links:
		if l.cells != z.cells:
			continue
		var mid: Vector3 = (l.top + l.bottom) * 0.5
		var up: float = UndergroundModules.by_id(&"couloir").ceiling
		for p: Vector3 in [l.top, mid, l.bottom]:
			z.floor_points.append(p)
			z.ceiling_points.append(p + Vector3.UP * up)
		var along: Vector3 = (l.bottom - l.top)
		along.y = 0.0
		var side: Vector3 = Vector3(-along.z, 0.0, along.x).normalized()
		for sg: float in [-1.0, 1.0]:
			z.wall_points.append(mid + side * sg * STAIR_HW + Vector3.UP * WALL_Y)
			z.wall_normals.append(-side * sg)
		z.center = mid
		z.height = up
		z.bounds = AABB(l.top, Vector3.ZERO).expand(l.bottom).expand(l.bottom + Vector3.UP * up).expand(l.basement)
		return


## Premier point de la surface depuis p (dans l'air) dans la direction d (repère du réseau).
func _march(p: Vector3, d: Vector3) -> Vector3:
	var at: Callable = field.along(p, d)
	var t: float = 0.0
	var prev: float = 0.0
	while t < MARCH_MAX:
		var next: float = t + MARCH_STEP
		if float(at.call(next)) >= 0.0:
			var a: float = prev
			var b: float = next
			for _i: int in REFINE:
				var m: float = (a + b) * 0.5
				if float(at.call(m)) >= 0.0:
					b = m
				else:
					a = m
			return p + d * a
		prev = next
		t = next
	return p + d * MARCH_MAX


## Normale de la surface en p (vers l'air, repère du réseau).
func _normal(p: Vector3) -> Vector3:
	var e: float = 0.05
	var g := Vector3(
		field.value(p + Vector3(e, 0, 0)) - field.value(p - Vector3(e, 0, 0)),
		field.value(p + Vector3(0, e, 0)) - field.value(p - Vector3(0, e, 0)),
		field.value(p + Vector3(0, 0, e)) - field.value(p - Vector3(0, 0, e)))
	return -g.normalized() if g.length_squared() > 1e-12 else Vector3.UP
