class_name FloorPlan
extends RefCounted
## Un niveau d'une maison (HousePlan) : sous-sol, rez-de-chaussée ou étage.
## - pièces (rectangles déjà découpés par HousePlan), dont la cage d'escalier s'il y en a une ;
## - types de pièces selon le niveau ;
## - graphe de portes (arbre couvrant depuis la pièce racine + quelques boucles) ;
## - fenêtres (soupiraux au sous-sol) ;
## - lignes de murs prêtes à être maillées.
## Mêmes coordonnées que HousePlan : x = x local, y = z local, façade avant vers +Z.
## Hauteurs : floor_y = dessus du plancher, ceiling_y() = plafond, slab = épaisseur du plancher.

enum Kind { BASEMENT, GROUND, UPPER }

const KIND_NAMES: PackedStringArray = ["sous-sol", "rez-de-chaussée", "étage"]
## Bas d'un soupirail au-dessus du terrain (repère de la maison, terrain à y = 0).
const VENT_MIN_Y := 0.08

var index: int = 0
var kind: int = Kind.GROUND
var floor_y: float = 0.02
var slab: float = 0.32
var wall_height: float = 2.8
## Rectangles de l'emprise du niveau (blocs de la maison, ou une partie pour un sous-sol partiel).
var footprint: Array[Rect2] = []
var rooms: Array[HousePlan.Room] = []
var openings: Array[HousePlan.Opening] = []
var walls: Array[HousePlan.WallLine] = []
## Paires de pièces qui peuvent recevoir une porte (index -> Array d'index voisins).
var door_candidates: Dictionary = {}
## Pièce racine : l'entrée au rez-de-chaussée, la cage d'escalier aux autres niveaux.
var entrance_room: int = 0
var stair_room: int = -1
var has_corridor: bool = false
## Trémie : emprise de la volée qui arrive du niveau du dessous (vide si aucune).
var hole := Rect2()

## Réglages posés par HousePlan avant generate().
var cage := Rect2()
## Cloison de la cage le long de la volée (ligne z) : ni porte ni fenêtre.
var flight_line: float = NAN
## Emprise du rez-de-chaussée : un mur de sous-sol n'a de soupirail que s'il donne dehors.
var outline: Array[Rect2] = []
var has_upper: bool = false
var rank: int = 0 ## 1 ou 2 pour les étages

var _rng: RandomNumberGenerator
var _corridor_rect := Rect2()


func ceiling_y() -> float:
	return floor_y + wall_height


func slab_bottom() -> float:
	return floor_y - slab


# ---------------------------------------------------------------------------
# Génération
# ---------------------------------------------------------------------------

## Crée les pièces à partir des rectangles (la cage et le couloir y figurent tels quels),
## puis types, portes et fenêtres. Faux si le niveau ne convient pas : le plan retente.
func generate(rng: RandomNumberGenerator, rects: Array[Rect2], corridor: Rect2) -> bool:
	_rng = rng
	rooms.clear()
	openings.clear()
	door_candidates.clear()
	stair_room = -1
	has_corridor = corridor.has_area()
	_corridor_rect = corridor
	for r: Rect2 in rects:
		var room := HousePlan.Room.new()
		room.id = rooms.size()
		room.level = index
		room.rect = r
		room.type = -1
		if cage.has_area() and r.is_equal_approx(cage):
			room.type = HousePlan.RoomType.STAIRS
			stair_room = room.id
		rooms.append(room)
	var ok: bool = _generate_graph()
	_rng = null
	return ok


func _generate_graph() -> bool:
	_compute_door_candidates()
	if not _graph_connected():
		return false
	var typed: bool = false
	match kind:
		Kind.GROUND:
			typed = _assign_ground()
		Kind.UPPER:
			typed = _assign_upper()
		_:
			typed = _assign_basement()
	if not typed:
		return false
	if not _place_doors():
		return false
	if kind == Kind.BASEMENT:
		_place_vents()
	else:
		_place_windows()
	return true


# ---------------------------------------------------------------------------
# Graphe des pièces
# ---------------------------------------------------------------------------

## Segment commun entre deux pièces, ou null.
func shared_edge(ra: Rect2, rb: Rect2) -> HousePlan.Edge:
	# Mur parallèle à X : bord bas/haut communs.
	for pair: Vector2 in [Vector2(ra.end.y, rb.position.y), Vector2(ra.position.y, rb.end.y)]:
		if absf(pair.x - pair.y) < HousePlan.EPS:
			var f: float = maxf(ra.position.x, rb.position.x)
			var t: float = minf(ra.end.x, rb.end.x)
			if t - f > HousePlan.EPS:
				return HousePlan.Edge.new(true, pair.x, f, t)
	for pair: Vector2 in [Vector2(ra.end.x, rb.position.x), Vector2(ra.position.x, rb.end.x)]:
		if absf(pair.x - pair.y) < HousePlan.EPS:
			var f: float = maxf(ra.position.y, rb.position.y)
			var t: float = minf(ra.end.y, rb.end.y)
			if t - f > HousePlan.EPS:
				return HousePlan.Edge.new(false, pair.x, f, t)
	return null


## Intervalle (min, max) où l'on peut centrer une porte de largeur w sur un segment ;
## vide (x > y) s'il n'y a pas la place.
## inward : 0 pour une cloison ; pour un mur extérieur, le signe du côté intérieur.
func door_range(along_x: bool, line: float, f: float, t: float, w: float, inward: float = 0.0) -> Vector2:
	var m_f: float = _end_margin(along_x, line, f, -1.0, inward)
	var m_t: float = _end_margin(along_x, line, t, 1.0, inward)
	return Vector2(f + m_f + w * 0.5, t - m_t - w * 0.5)


func _end_margin(along_x: bool, line: float, u: float, dir: float, inward: float) -> float:
	# Bout du segment contre un mur extérieur : il faut dégager son épaisseur.
	var beyond: float = u + dir * 0.05
	var s1: float = 0.05 if inward == 0.0 else 0.05 * inward
	var s2: float = -0.05 if inward == 0.0 else 0.05 * inward
	var p1: Vector2 = Vector2(beyond, line + s1) if along_x else Vector2(line + s1, beyond)
	var p2: Vector2 = Vector2(beyond, line + s2) if along_x else Vector2(line + s2, beyond)
	if not is_inside(p1) or not is_inside(p2):
		return HousePlan.EXT_T + 0.15
	return HousePlan.INT_T * 0.5 + 0.15


## Cloison de la cage d'escalier qui longe la volée : ni porte, ni fenêtre.
func on_flight_side(room_id: int, along_x: bool, line: float) -> bool:
	return room_id == stair_room and along_x and absf(line - flight_line) < HousePlan.EPS


func _compute_door_candidates() -> void:
	for room: HousePlan.Room in rooms:
		door_candidates[room.id] = []
	for i: int in rooms.size():
		for j: int in range(i + 1, rooms.size()):
			var e: HousePlan.Edge = shared_edge(rooms[i].rect, rooms[j].rect)
			if e == null or not _fits(door_range(e.along_x, e.line, e.f, e.t, HousePlan.DOOR_W)):
				continue
			if on_flight_side(i, e.along_x, e.line) or on_flight_side(j, e.along_x, e.line):
				continue
			(door_candidates[i] as Array).append(j)
			(door_candidates[j] as Array).append(i)


func _graph_connected() -> bool:
	var seen: Dictionary = {0: true}
	var stack: Array[int] = [0]
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		for nb: int in door_candidates[cur]:
			if not seen.has(nb):
				seen[nb] = true
				stack.append(nb)
	return seen.size() == rooms.size()


## Plus long morceau extérieur du bord +Z de la pièce (from, to), ou Vector2.ZERO.
func _front_segment(room: HousePlan.Room) -> Vector2:
	var best := Vector2.ZERO
	for p: Vector2 in exterior_pieces(room, true, 1.0):
		if p.y - p.x > best.y - best.x:
			best = p
	return best


static func _fits(r: Vector2) -> bool:
	return r.x <= r.y


## Morceaux d'un bord de pièce qui donnent sur l'extérieur du niveau : (from, to).
## along_x + side : bord haut (+1, z = end.y) / bas (-1) ; sinon bord droit (+1) / gauche (-1).
func exterior_pieces(room: HousePlan.Room, along_x: bool, side: float) -> Array[Vector2]:
	var r: Rect2 = room.rect
	var line: float = 0.0
	var f: float = 0.0
	var t: float = 0.0
	if along_x:
		line = r.end.y if side > 0.0 else r.position.y
		f = r.position.x
		t = r.end.x
	else:
		line = r.end.x if side > 0.0 else r.position.x
		f = r.position.y
		t = r.end.y
	var covered: Array[Vector2] = []
	for other: HousePlan.Room in rooms:
		if other.id == room.id:
			continue
		var e: HousePlan.Edge = shared_edge(r, other.rect)
		if e == null or e.along_x != along_x or absf(e.line - line) > HousePlan.EPS:
			continue
		covered.append(Vector2(e.f, e.t))
	covered.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var out: Array[Vector2] = []
	var cur: float = f
	for c: Vector2 in covered:
		if c.x > cur + HousePlan.EPS:
			out.append(Vector2(cur, c.x))
		cur = maxf(cur, c.y)
	if t > cur + HousePlan.EPS:
		out.append(Vector2(cur, t))
	return out


# ---------------------------------------------------------------------------
# Types de pièces
# ---------------------------------------------------------------------------

## Rez-de-chaussée : entrée, salon, cuisine ; salle de bain et chambres s'il n'y a pas d'étage.
func _assign_ground() -> bool:
	if has_corridor:
		for room: HousePlan.Room in rooms:
			if room.rect.is_equal_approx(_corridor_rect):
				room.type = HousePlan.RoomType.CORRIDOR
				entrance_room = room.id
		var fs: Vector2 = _front_segment(rooms[entrance_room])
		if fs.y - fs.x < 1.4:
			return false
	else:
		var best: int = -1
		var best_score: float = -INF
		for room: HousePlan.Room in rooms:
			if room.type != -1:
				continue
			var seg: Vector2 = _front_segment(room)
			if seg.y - seg.x < 1.6:
				continue
			var score: float = room.rect.end.y * 2.0 - absf(room.rect.get_center().x) * 0.4 + _rng.randf() * 2.0
			if score > best_score:
				best_score = score
				best = room.id
		if best < 0:
			return false
		entrance_room = best
		rooms[best].type = HousePlan.RoomType.HALL if rooms[best].area() <= 9.0 else HousePlan.RoomType.LIVING

	var entrance: HousePlan.Room = rooms[entrance_room]
	# Salon : plus grande pièce voisine de l'entrée.
	if entrance.type != HousePlan.RoomType.LIVING:
		var living: int = _pick(_neighbors_of(entrance.id), func(r: HousePlan.Room) -> float: return r.area())
		if living < 0:
			return false
		rooms[living].type = HousePlan.RoomType.LIVING
	var living_id: int = entrance.id
	for room: HousePlan.Room in rooms:
		if room.type == HousePlan.RoomType.LIVING:
			living_id = room.id
	# Cuisine : voisine du salon ou de l'entrée, de taille moyenne.
	var kitchen_pool: Array[int] = _neighbors_of(living_id)
	for nb: int in _neighbors_of(entrance.id):
		if not kitchen_pool.has(nb):
			kitchen_pool.append(nb)
	var kitchen: int = _pick(kitchen_pool, func(r: HousePlan.Room) -> float: return 20.0 - absf(r.area() - 11.0) + _rng.randf() * 4.0)
	if kitchen < 0:
		kitchen = _pick(_unassigned(), func(r: HousePlan.Room) -> float: return r.area())
	if kitchen < 0:
		return false
	rooms[kitchen].type = HousePlan.RoomType.KITCHEN
	# Salle de bain : petite pièce ; à l'étage s'il y en a un.
	if not has_upper:
		var bath: int = _pick(_unassigned(), func(r: HousePlan.Room) -> float: return -r.area() + (3.0 if _touches_type(r, [HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.HALL]) else 0.0) + _rng.randf())
		if bath < 0:
			return false
		rooms[bath].type = HousePlan.RoomType.BATHROOM
	# Débarras : la plus petite pièce restante si elle est petite, ou une chance sur trois.
	var smallest: int = _pick(_unassigned(), func(r: HousePlan.Room) -> float: return -r.area())
	if smallest >= 0 and (rooms[smallest].area() < 7.5 or _rng.randf() < 0.3):
		rooms[smallest].type = HousePlan.RoomType.STORAGE
	# Le reste en chambres (trois au plus, une seule s'il y a un étage) ; au-delà, débarras
	# (petite pièce) ou second salon.
	var max_bedrooms: int = 1 if has_upper else 3
	var spare: Array[int] = _unassigned()
	spare.sort_custom(func(a: int, b: int) -> bool: return rooms[a].area() > rooms[b].area())
	var bedrooms: int = 0
	for id: int in spare:
		if bedrooms < max_bedrooms:
			rooms[id].type = HousePlan.RoomType.BEDROOM
			bedrooms += 1
		else:
			rooms[id].type = HousePlan.RoomType.STORAGE if rooms[id].area() < 12.0 else HousePlan.RoomType.LIVING
	return true


## Étage : une salle de bain (toujours au premier, une fois sur deux au second), des chambres,
## un débarras pour une très petite pièce.
func _assign_upper() -> bool:
	entrance_room = stair_room
	if _unassigned().is_empty():
		return false
	if _unassigned().size() >= 2 and (rank == 1 or _rng.randf() < 0.5):
		var bath: int = _pick(_unassigned(), func(r: HousePlan.Room) -> float: return -r.area() + (3.0 if _touches_type(r, [HousePlan.RoomType.STAIRS]) else 0.0) + _rng.randf())
		rooms[bath].type = HousePlan.RoomType.BATHROOM
	var smallest: int = _pick(_unassigned(), func(r: HousePlan.Room) -> float: return -r.area())
	if _unassigned().size() >= 2 and rooms[smallest].area() < 6.5 and _rng.randf() < 0.6:
		rooms[smallest].type = HousePlan.RoomType.STORAGE
	var spare: Array[int] = _unassigned()
	spare.sort_custom(func(a: int, b: int) -> bool: return rooms[a].area() > rooms[b].area())
	var bedrooms: int = 0
	for id: int in spare:
		rooms[id].type = HousePlan.RoomType.BEDROOM if bedrooms < 4 else HousePlan.RoomType.STORAGE
		bedrooms += 1
	return true


## Sous-sol : des caves, et un débarras pour la plus petite pièce.
func _assign_basement() -> bool:
	entrance_room = stair_room
	if _unassigned().is_empty():
		return false
	var smallest: int = _pick(_unassigned(), func(r: HousePlan.Room) -> float: return -r.area())
	if _unassigned().size() >= 2 and (rooms[smallest].area() < 8.0 or _rng.randf() < 0.4):
		rooms[smallest].type = HousePlan.RoomType.STORAGE
	for id: int in _unassigned():
		rooms[id].type = HousePlan.RoomType.CELLAR
	return true


func _neighbors_of(id: int) -> Array[int]:
	var out: Array[int] = []
	for nb: int in door_candidates[id]:
		if rooms[nb].type == -1:
			out.append(nb)
	return out


func _unassigned() -> Array[int]:
	var out: Array[int] = []
	for room: HousePlan.Room in rooms:
		if room.type == -1:
			out.append(room.id)
	return out


func _touches_type(r: HousePlan.Room, types: Array) -> bool:
	for nb: int in door_candidates[r.id]:
		if types.has(rooms[nb].type):
			return true
	return false


func _pick(pool: Array[int], score: Callable) -> int:
	var best: int = -1
	var best_score: float = -INF
	for id: int in pool:
		var s: float = score.call(rooms[id])
		if s > best_score:
			best_score = s
			best = id
	return best


# ---------------------------------------------------------------------------
# Portes
# ---------------------------------------------------------------------------

## Coût d'une porte entre deux pièces : les pièces de passage sont préférées comme pivots,
## la salle de bain et le débarras restent des culs-de-sac.
func _edge_cost(from: int, to: int) -> float:
	var tf: int = rooms[from].type
	var tt: int = rooms[to].type
	var hubs: Array = [HousePlan.RoomType.HALL, HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.LIVING, HousePlan.RoomType.STAIRS]
	var cost: float = 4.0
	if hubs.has(tf):
		cost = 1.0
	elif tf == HousePlan.RoomType.KITCHEN:
		cost = 2.5
	elif tf == HousePlan.RoomType.CELLAR:
		cost = 3.0
	elif tf == HousePlan.RoomType.BEDROOM:
		cost = 6.0
	else:
		cost = 30.0
	if tt == HousePlan.RoomType.BATHROOM and tf == HousePlan.RoomType.KITCHEN:
		cost += 6.0
	return cost + _rng.randf() * 2.0


func _place_doors() -> bool:
	var in_tree: Dictionary = {entrance_room: true}
	var edges: Array[Vector2i] = []
	while in_tree.size() < rooms.size():
		var best_cost: float = INF
		var best := Vector2i(-1, -1)
		for from: int in in_tree.keys():
			for to: int in door_candidates[from]:
				if in_tree.has(to):
					continue
				var c: float = _edge_cost(from, to)
				if c < best_cost:
					best_cost = c
					best = Vector2i(from, to)
		if best.x < 0:
			return false
		in_tree[best.y] = true
		edges.append(best)
	# Boucles : portes supplémentaires entre pièces de passage (ou chambre - pièce de passage).
	var loop_types: Array = [HousePlan.RoomType.HALL, HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.LIVING,
		HousePlan.RoomType.KITCHEN, HousePlan.RoomType.STAIRS, HousePlan.RoomType.CELLAR]
	var extra: Array[Vector2i] = []
	for i: int in rooms.size():
		for j: int in door_candidates[i]:
			if j <= i or _has_edge(edges, i, j):
				continue
			var ti: int = rooms[i].type
			var tj: int = rooms[j].type
			var ok: bool = loop_types.has(ti) and loop_types.has(tj)
			ok = ok or (ti == HousePlan.RoomType.BEDROOM and loop_types.has(tj)) or (tj == HousePlan.RoomType.BEDROOM and loop_types.has(ti))
			if ok:
				extra.append(Vector2i(i, j))
	_shuffle(extra)
	var max_loops: int = _rng.randi_range(1, 2)
	for e: Vector2i in extra:
		if max_loops <= 0:
			break
		edges.append(e)
		max_loops -= 1

	var public: Array = [HousePlan.RoomType.HALL, HousePlan.RoomType.LIVING, HousePlan.RoomType.KITCHEN,
		HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.CELLAR]
	for e: Vector2i in edges:
		var a: int = e.x
		var b: int = e.y
		var se: HousePlan.Edge = shared_edge(rooms[a].rect, rooms[b].rect)
		var o := HousePlan.Opening.new()
		o.room_a = a
		o.room_b = b
		o.along_x = se.along_x
		o.line = se.line
		o.kind = HousePlan.Kind.DOOR
		o.width = HousePlan.DOOR_W
		o.top = HousePlan.DOOR_H
		var span: float = se.t - se.f
		if public.has(rooms[a].type) and public.has(rooms[b].type) and span >= 3.0 and _rng.randf() < 0.45:
			o.kind = HousePlan.Kind.ARCH
			o.width = HousePlan._snap(_rng.randf_range(1.2, minf(1.8, span - 1.2)), 0.05)
			o.top = minf(2.25, wall_height - 0.3)
		var rng_range: Vector2 = door_range(o.along_x, o.line, se.f, se.t, o.width)
		if not _fits(rng_range):
			o.kind = HousePlan.Kind.DOOR
			o.width = HousePlan.DOOR_W
			o.top = HousePlan.DOOR_H
			rng_range = door_range(o.along_x, o.line, se.f, se.t, o.width)
		o.center = clampf(HousePlan._snap(_rng.randf_range(rng_range.x, rng_range.y), 0.05), rng_range.x, rng_range.y)
		openings.append(o)
	if kind == Kind.GROUND:
		return _place_exterior_doors()
	return true


## Porte d'entrée sur la façade +Z de la pièce d'entrée ; parfois une porte de derrière depuis la cuisine.
func _place_exterior_doors() -> bool:
	var seg: Vector2 = _front_segment(rooms[entrance_room])
	var front := HousePlan.Opening.new()
	front.kind = HousePlan.Kind.FRONT_DOOR
	front.room_a = entrance_room
	front.room_b = -1
	front.along_x = true
	front.line = rooms[entrance_room].rect.end.y
	front.outward = 1.0
	front.width = HousePlan.FRONT_DOOR_W
	front.top = HousePlan.DOOR_H + 0.05
	var fr: Vector2 = door_range(true, front.line, seg.x, seg.y, front.width, -1.0)
	if not _fits(fr):
		return false
	var mid: float = (fr.x + fr.y) * 0.5
	front.center = clampf(HousePlan._snap(mid + _rng.randf_range(-0.6, 0.6), 0.05), fr.x, fr.y)
	openings.append(front)

	if _rng.randf() < 0.4:
		for room: HousePlan.Room in rooms:
			if room.type != HousePlan.RoomType.KITCHEN:
				continue
			for side: int in [0, 2, 3]:
				var ax: bool = side < 2
				var sg: float = -1.0 if side % 2 == 0 else 1.0
				for piece: Vector2 in exterior_pieces(room, ax, sg):
					var line: float = _side_line(room.rect, ax, sg)
					var dr: Vector2 = door_range(ax, line, piece.x, piece.y, HousePlan.DOOR_W, -sg)
					if not _fits(dr) or _has_back_door():
						continue
					var back := HousePlan.Opening.new()
					back.kind = HousePlan.Kind.BACK_DOOR
					back.room_a = room.id
					back.room_b = -1
					back.along_x = ax
					back.line = line
					back.outward = sg
					back.width = HousePlan.DOOR_W
					back.top = HousePlan.DOOR_H
					back.center = clampf(HousePlan._snap(_rng.randf_range(dr.x, dr.y), 0.05), dr.x, dr.y)
					openings.append(back)
	return true


func _has_back_door() -> bool:
	for o: HousePlan.Opening in openings:
		if o.kind == HousePlan.Kind.BACK_DOOR:
			return true
	return false


func _has_edge(edges: Array[Vector2i], a: int, b: int) -> bool:
	for e: Vector2i in edges:
		if (e.x == a and e.y == b) or (e.x == b and e.y == a):
			return true
	return false


static func _side_line(r: Rect2, ax: bool, sg: float) -> float:
	if ax:
		return r.end.y if sg > 0.0 else r.position.y
	return r.end.x if sg > 0.0 else r.position.x


# ---------------------------------------------------------------------------
# Fenêtres
# ---------------------------------------------------------------------------

func _place_windows() -> void:
	var boarded_chance: float = _rng.randf_range(0.0, 0.45)
	for room: HousePlan.Room in rooms:
		for side: int in 4:
			var ax: bool = side < 2
			var sg: float = -1.0 if side % 2 == 0 else 1.0
			var line: float = _side_line(room.rect, ax, sg)
			if on_flight_side(room.id, ax, line):
				continue
			for piece: Vector2 in exterior_pieces(room, ax, sg):
				var f: float = piece.x + HousePlan.EXT_T + 0.35
				var t: float = piece.y - HousePlan.EXT_T - 0.35
				var length: float = t - f
				if length < 0.7:
					continue
				var w: float = _rng.randf_range(0.8, 1.3)
				var sill: float = _rng.randf_range(0.85, 1.0)
				var h: float = minf(_rng.randf_range(1.05, 1.35), wall_height - sill - 0.3)
				var count: int = 0
				match room.type:
					HousePlan.RoomType.BATHROOM, HousePlan.RoomType.STORAGE:
						w = 0.6
						sill = 1.45
						h = minf(0.6, wall_height - sill - 0.3)
						count = 1 if _rng.randf() < 0.6 else 0
					HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.STAIRS:
						count = 1 if _rng.randf() < 0.35 else 0
					_:
						var max_n: int = maxi(1, floori((length + 0.8) / 2.6))
						count = _rng.randi_range(0 if length < 2.0 else 1, max_n)
				if w > length:
					continue
				var slot: float = length / float(maxi(count, 1))
				for k: int in count:
					var c: float = f + slot * (k + 0.5) + _rng.randf_range(-0.2, 0.2) * maxf(slot - w, 0.0)
					c = clampf(c, f + w * 0.5, t - w * 0.5)
					if _blocked_by_door(ax, line, c - w * 0.5 - 0.35, c + w * 0.5 + 0.35):
						continue
					_add_window(room.id, ax, line, sg, c, w, sill, sill + h, boarded_chance)


## Soupiraux : petites ouvertures en haut des murs du sous-sol, au-dessus du terrain,
## seulement sur les murs qui donnent dehors (pas sous la maison).
func _place_vents() -> void:
	var boarded_chance: float = _rng.randf_range(0.1, 0.5)
	var top: float = wall_height - 0.06
	var bottom: float = maxf(top - 0.34, VENT_MIN_Y - floor_y)
	if top - bottom < 0.18:
		return
	for room: HousePlan.Room in rooms:
		for side: int in 4:
			var ax: bool = side < 2
			var sg: float = -1.0 if side % 2 == 0 else 1.0
			var line: float = _side_line(room.rect, ax, sg)
			if on_flight_side(room.id, ax, line):
				continue
			for piece: Vector2 in exterior_pieces(room, ax, sg):
				var mid: float = (piece.x + piece.y) * 0.5
				var out_pt: Vector2 = Vector2(mid, line + sg * 0.05) if ax else Vector2(line + sg * 0.05, mid)
				if _in_outline(out_pt):
					continue
				var f: float = piece.x + HousePlan.EXT_T + 0.3
				var t: float = piece.y - HousePlan.EXT_T - 0.3
				if t - f < 0.6 or _rng.randf() > 0.7:
					continue
				var w: float = minf(_rng.randf_range(0.5, 0.8), t - f)
				var c: float = _rng.randf_range(f + w * 0.5, t - w * 0.5)
				if _blocked_by_door(ax, line, c - w * 0.5 - 0.2, c + w * 0.5 + 0.2):
					continue
				_add_window(room.id, ax, line, sg, c, w, bottom, top, boarded_chance)


func _add_window(room_id: int, ax: bool, line: float, sg: float, c: float, w: float, bottom: float, top: float, boarded_chance: float) -> void:
	var o := HousePlan.Opening.new()
	o.kind = HousePlan.Kind.WINDOW
	o.room_a = room_id
	o.room_b = -1
	o.along_x = ax
	o.line = line
	o.outward = sg
	o.center = HousePlan._snap(c, 0.05)
	o.width = HousePlan._snap(w, 0.05)
	o.bottom = bottom
	o.top = top
	o.boarded = _rng.randf() < boarded_chance
	o.glass = not o.boarded and _rng.randf() < 0.55
	openings.append(o)


func _blocked_by_door(ax: bool, line: float, u0: float, u1: float) -> bool:
	for o: HousePlan.Opening in openings:
		if o.along_x == ax and absf(o.line - line) < HousePlan.EPS and o.u1() > u0 and o.u0() < u1:
			return true
	return false


func _in_outline(p: Vector2) -> bool:
	for r: Rect2 in outline:
		if r.has_point(p):
			return true
	return false


# ---------------------------------------------------------------------------
# Murs
# ---------------------------------------------------------------------------

func build_wall_lines() -> void:
	walls.clear()
	# Segments bruts regroupés par ligne de mur.
	# Cloisons : clé "x|line" ou "z|line" ; façades : clé "x|line|outward". Valeur : Array[Vector2].
	var interior: Dictionary = {}
	var exterior: Dictionary = {}
	for i: int in rooms.size():
		for j: int in range(i + 1, rooms.size()):
			var e: HousePlan.Edge = shared_edge(rooms[i].rect, rooms[j].rect)
			if e == null:
				continue
			var key: String = "%s|%.3f" % ["x" if e.along_x else "z", e.line]
			if not interior.has(key):
				interior[key] = [] as Array[Vector2]
			var list: Array[Vector2] = interior[key]
			list.append(Vector2(e.f, e.t))
	for room: HousePlan.Room in rooms:
		for side: int in 4:
			var ax: bool = side < 2
			var sg: float = -1.0 if side % 2 == 0 else 1.0
			var line: float = _side_line(room.rect, ax, sg)
			for piece: Vector2 in exterior_pieces(room, ax, sg):
				var key: String = "%s|%.3f|%d" % ["x" if ax else "z", line, int(sg)]
				if not exterior.has(key):
					exterior[key] = [] as Array[Vector2]
				var list: Array[Vector2] = exterior[key]
				list.append(piece)

	var interior_lines: Array[HousePlan.WallLine] = []
	for key: String in interior.keys():
		var parts: PackedStringArray = key.split("|")
		var list: Array[Vector2] = interior[key]
		for iv: Vector2 in _merge(list):
			var wl := HousePlan.WallLine.new()
			wl.along_x = parts[0] == "x"
			wl.line = float(parts[1])
			wl.a = iv.x
			wl.b = iv.y
			wl.p0 = wl.line - HousePlan.INT_T * 0.5
			wl.p1 = wl.line + HousePlan.INT_T * 0.5
			interior_lines.append(wl)
	# Bouts des cloisons : aux jonctions en L, les murs parallèles à X ont la priorité.
	for wl: HousePlan.WallLine in interior_lines:
		var na: float = _interior_end(wl, wl.a, -1.0, interior_lines)
		var nb: float = _interior_end(wl, wl.b, 1.0, interior_lines)
		wl.a = na
		wl.b = nb
		walls.append(wl)

	for key: String in exterior.keys():
		var parts: PackedStringArray = key.split("|")
		var list: Array[Vector2] = exterior[key]
		for iv: Vector2 in _merge(list):
			var wl := HousePlan.WallLine.new()
			wl.exterior = true
			wl.along_x = parts[0] == "x"
			wl.line = float(parts[1])
			wl.outward = float(parts[2])
			wl.a = iv.x
			wl.b = iv.y
			if wl.outward > 0.0:
				wl.p0 = wl.line - HousePlan.EXT_T
				wl.p1 = wl.line
			else:
				wl.p0 = wl.line
				wl.p1 = wl.line + HousePlan.EXT_T
			var na: float = _exterior_end(wl, wl.a, -1.0)
			var nb: float = _exterior_end(wl, wl.b, 1.0)
			wl.a = na
			wl.b = nb
			walls.append(wl)


func _merge(intervals: Array[Vector2]) -> Array[Vector2]:
	intervals.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var out: Array[Vector2] = []
	for iv: Vector2 in intervals:
		if not out.is_empty() and iv.x <= out[out.size() - 1].y + HousePlan.EPS:
			var last: Vector2 = out[out.size() - 1]
			last.y = maxf(last.y, iv.y)
			out[out.size() - 1] = last
		else:
			out.append(iv)
	return out


func _interior_end(wl: HousePlan.WallLine, u: float, dir: float, lines: Array[HousePlan.WallLine]) -> float:
	var beyond: float = u + dir * 0.05
	var q1: Vector2 = Vector2(beyond, wl.line + 0.05) if wl.along_x else Vector2(wl.line + 0.05, beyond)
	var q2: Vector2 = Vector2(beyond, wl.line - 0.05) if wl.along_x else Vector2(wl.line - 0.05, beyond)
	if not is_inside(q1) or not is_inside(q2):
		return u - dir * HousePlan.EXT_T * 0.5
	for other: HousePlan.WallLine in lines:
		if other.along_x == wl.along_x or absf(other.line - u) > HousePlan.EPS:
			continue
		if wl.line > other.a + HousePlan.EPS and wl.line < other.b - HousePlan.EPS:
			# La cloison perpendiculaire passe : on s'arrête contre sa face.
			return u - dir * HousePlan.INT_T * 0.5
	return u + dir * HousePlan.INT_T * 0.5 if wl.along_x else u - dir * HousePlan.INT_T * 0.5


func _exterior_end(wl: HousePlan.WallLine, u: float, dir: float) -> float:
	var beyond: float = u + dir * 0.05
	var inward: float = wl.line - wl.outward * 0.05
	var q: Vector2 = Vector2(beyond, inward) if wl.along_x else Vector2(inward, beyond)
	var reflex: bool = is_inside(q)
	if wl.along_x:
		return u + dir * HousePlan.EXT_T if reflex else u
	return u if reflex else u - dir * HousePlan.EXT_T


# ---------------------------------------------------------------------------
# Requêtes
# ---------------------------------------------------------------------------

func is_inside(p: Vector2) -> bool:
	return room_at(p) >= 0


func room_at(p: Vector2) -> int:
	for room: HousePlan.Room in rooms:
		var r: Rect2 = room.rect
		if p.x >= r.position.x and p.x < r.end.x and p.y >= r.position.y and p.y < r.end.y:
			return room.id
	return -1


func front_door() -> HousePlan.Opening:
	for o: HousePlan.Opening in openings:
		if o.kind == HousePlan.Kind.FRONT_DOOR:
			return o
	return null


## Pièces du niveau accessibles depuis sa pièce racine en passant par les portes.
func reachable_rooms() -> Dictionary:
	var seen: Dictionary = {entrance_room: true}
	var stack: Array[int] = [entrance_room]
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		for other: int in door_neighbors(cur):
			if not seen.has(other):
				seen[other] = true
				stack.append(other)
	return seen


## Pièces reliées à id par une porte ou un passage.
func door_neighbors(id: int) -> Array[int]:
	var out: Array[int] = []
	for o: HousePlan.Opening in openings:
		if not o.is_door() or o.room_b < 0:
			continue
		if o.room_a == id:
			out.append(o.room_b)
		elif o.room_b == id:
			out.append(o.room_a)
	return out


func describe() -> String:
	var parts: PackedStringArray = []
	for room: HousePlan.Room in rooms:
		parts.append("%s %.1fm²" % [HousePlan.TYPE_NAMES[room.type], room.area()])
	return "%s%s [%s]" % [KIND_NAMES[kind], " %d" % rank if kind == Kind.UPPER else "", ", ".join(parts)]


func _shuffle(arr: Array) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
