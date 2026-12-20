class_name UndergroundLinks
extends RefCounted
## Caves reliées : place une trappe dans le sol d'une pièce du sous-sol (plan de la maison
## recalculé à l'identique depuis sa graine), aligne l'escalier sur une ligne de cases du réseau,
## le fait descendre jusqu'à un niveau de galerie, puis relie son pied au réseau (passage au
## plus court, cases libres). Seules les maisons tournées comme le réseau (à un quart de tour
## près) peuvent être reliées : l'escalier suit les axes du réseau.

## Tolérance d'alignement entre la maison et le réseau (radians).
const ALIGN_EPS := 0.01
## Longueur minimale du passage plat entre le pied de l'escalier et le bord de case (m).
const PASSAGE_MIN := 0.4
## Marge autour de la cage d'escalier de la maison (m).
const CAGE_MARGIN := 0.3
## Recul des points de liaison de navigation de part et d'autre du bord de la trappe (m).
const LINK_IN := 0.5
const LINK_OUT := 0.6


## Trappe possible dans une pièce, repère du réseau.
class Fit:
	var lot: Lot
	var plan: HousePlan
	var room: HousePlan.Room
	var side: int = 0
	## Haut de l'escalier (bord du trou côté palier) : coordonnée le long de l'axe, et en travers.
	var a0: float = 0.0
	var across: float = 0.0


var net: UndergroundNetwork
var tuning: UndergroundTuning
var ctx: GenContext
var layout: UndergroundLayout
var corridor_ceiling: float = 2.0
## Lot de la maison en cours de liaison.
var _lot: Lot


func _init(p_layout: UndergroundLayout, p_ceiling: float) -> void:
	layout = p_layout
	net = p_layout.net
	tuning = p_layout.tuning
	ctx = p_layout.ctx
	corridor_ceiling = p_ceiling


## Plan de la maison du lot, identique à celui que ProceduralHouse construira.
static func plan_for(lot: Lot, c: GenContext) -> HousePlan:
	return HousePlan.new(lot.house_seed, ProceduralHouse.basement_depth_for(lot.height, c.water_level))


func aligned(lot: Lot) -> bool:
	return absf(wrapf(lot.yaw - net.yaw, -PI * 0.25, PI * 0.25)) < ALIGN_EPS


func hole_length() -> float:
	return (tuning.stair_headroom + HousePlan.SLAB) / tan(deg_to_rad(tuning.stair_angle_deg))


## Toutes les trappes possibles d'une maison (pièces du sous-sol x 4 sens), dans l'ordre tiré.
func fits(lot: Lot, plan: HousePlan, rng: RandomNumberGenerator, free_across: bool) -> Array[Fit]:
	var out: Array[Fit] = []
	if plan.basement == HousePlan.Basement.NONE or plan.levels[0].kind != FloorPlan.Kind.BASEMENT:
		return out
	for room: HousePlan.Room in plan.levels[0].rooms:
		for side: int in 4:
			var f: Fit = fit_room(lot, plan, room, side, free_across)
			if f != null:
				out.append(f)
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Fit = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## Trappe dans room, escalier vers side (repère du réseau). free_across : sans ligne de cases
## imposée (le réseau sera calé dessus). null si elle ne tient pas.
func fit_room(lot: Lot, plan: HousePlan, room: HousePlan.Room, side: int, free_across: bool) -> Fit:
	var r: Rect2 = _to_net(lot, room.rect).grow(-tuning.hatch_wall_margin)
	var along_x: bool = side % 2 == 0
	var d: float = 1.0 if side < 2 else -1.0
	var lo_a: float = r.position.x if along_x else r.position.y
	var hi_a: float = r.end.x if along_x else r.end.y
	var lo_c: float = r.position.y if along_x else r.position.x
	var hi_c: float = r.end.y if along_x else r.end.x
	var need: float = tuning.hatch_landing + hole_length()
	if hi_a - lo_a < need:
		return null
	var half_w: float = tuning.hatch_width * 0.5
	var c: float = (lo_c + hi_c) * 0.5
	if not free_across:
		c = ceilf((lo_c + half_w) / net.cell) * net.cell
	if c - half_w < lo_c - 0.001 or c + half_w > hi_c + 0.001:
		return null
	var f := Fit.new()
	f.lot = lot
	f.plan = plan
	f.room = room
	f.side = side
	f.a0 = lo_a + tuning.hatch_landing if d > 0.0 else hi_a - tuning.hatch_landing
	f.across = c
	var fp: FloorPlan = plan.levels[0]
	var house_rect: Rect2 = _to_house(lot, _hatch_rect(f, true))
	for avoid: Rect2 in [fp.cage, fp.hole]:
		if avoid.has_area() and house_rect.intersects(avoid.grow(CAGE_MARGIN)):
			return null
	return f


## Trou (et palier si with_landing) dans le repère du réseau.
func _hatch_rect(f: Fit, with_landing: bool) -> Rect2:
	var d: float = 1.0 if f.side < 2 else -1.0
	var a1: float = f.a0 + d * hole_length()
	var a_back: float = f.a0 - d * (tuning.hatch_landing if with_landing else 0.0)
	var lo: float = minf(a_back, a1)
	var hi: float = maxf(a_back, a1)
	var hw: float = tuning.hatch_width * 0.5
	if f.side % 2 == 0:
		return Rect2(lo, f.across - hw, hi - lo, 2.0 * hw)
	return Rect2(f.across - hw, lo, 2.0 * hw, hi - lo)


## Réalise la liaison (escalier, passage, cases jusqu'au réseau). null si impossible.
func realize(f: Fit, allowed: Dictionary[Vector2i, bool]) -> UndergroundNetwork.Link:
	_lot = f.lot
	var fp: FloorPlan = f.plan.levels[0]
	var y_floor: float = f.lot.height + fp.floor_y
	var y_max: float = y_floor - fp.slab - corridor_ceiling - UndergroundLayout.CEIL_T - 0.05
	var lv: int = mini(floori((y_max - net.y_ref) / net.step), 0)
	if lv < -tuning.max_depth_levels:
		return null
	var y_t: float = net.level_y(lv)
	var run: float = (y_floor - y_t) / tan(deg_to_rad(tuning.stair_angle_deg))
	var d: float = 1.0 if f.side < 2 else -1.0
	var foot: float = f.a0 + d * (run + PASSAGE_MIN)
	# Dernière case de l'escalier : celle dont le bord (dans le sens de la descente) dépasse le pied.
	var k_last: int = ceili(foot / net.cell - 0.5) if d > 0.0 else floori(foot / net.cell + 0.5)
	var ci: int = roundi(f.across / net.cell)
	var k0: int = roundi(f.a0 / net.cell)
	var dir_v: Vector2i = UndergroundNetwork.DIRS[f.side]
	var cells: Array[Vector2i] = []
	var k: int = k0
	while true:
		var at: Vector2i = Vector2i(k, ci) if f.side % 2 == 0 else Vector2i(ci, k)
		if net.has(at) or _other_lot(at) or not (allowed.has(at) or layout.usable(at)):
			return null
		cells.append(at)
		if k == k_last:
			break
		k += int(d)
	var next: Vector2i = cells.back() + dir_v
	var path: Array[Vector2i] = _route(next, lv, f.side)
	if path.is_empty() and not _joinable(next, lv, f.side):
		return null
	# Côté du raccord choisi avant l'écriture : ensuite, les cases du passage (galeries du même
	# niveau) seraient prises pour la galerie à rejoindre.
	var join_side: int = f.side if path.is_empty() else _join_side(path.back(), lv)
	# Écriture : cases de l'escalier, passage jusqu'à la galerie.
	for at: Vector2i in cells:
		var c: UndergroundNetwork.Cell = net.add(at)
		c.role = UndergroundNetwork.Role.LINK
		c.level = lv
		# Seul le sens de la descente : le haut de l'escalier donne sur la cave, pas sur une case.
		c.mask = (1 << f.side) | (0 if at == cells[0] else 1 << ((f.side + 2) % 4))
	var chain: Array[Vector2i] = cells.duplicate()
	for at: Vector2i in path:
		var c: UndergroundNetwork.Cell = net.add(at)
		c.level = lv
		chain.append(at)
	for i: int in range(cells.size() - 1, chain.size() - 1):
		var side: int = UndergroundNetwork.DIRS.find(chain[i + 1] - chain[i])
		net.connect_cells(chain[i], side)
	var last: Vector2i = chain.back()
	net.connect_cells(last, join_side)
	var link := UndergroundNetwork.Link.new()
	link.house_seed = f.lot.house_seed
	link.cells = cells
	link.joins = last + UndergroundNetwork.DIRS[join_side]
	link.hatch = _hatch(f)
	var tan_a: float = tan(deg_to_rad(tuning.stair_angle_deg))
	link.top = _world(f, f.a0 + d * LINK_IN, y_floor - LINK_IN * tan_a)
	link.basement = _world(f, f.a0 - d * LINK_OUT, y_floor)
	link.bottom = _world(f, f.a0 + d * run, y_t)
	link.side = f.side
	link.a0 = f.a0
	link.across = f.across
	link.hole_len = hole_length()
	link.run = run
	link.y_floor = y_floor
	link.y_foot = y_t
	net.links.append(link)
	return link


## Pied de l'escalier en a_end : la case suivante (next) est déjà une galerie plate du bon niveau.
func _joinable(at: Vector2i, lv: int, side: int) -> bool:
	var c: UndergroundNetwork.Cell = net.get_cell(at)
	return c != null and _accepts(c, lv) and side >= 0


func _accepts(c: UndergroundNetwork.Cell, lv: int) -> bool:
	return c.role == UndergroundNetwork.Role.GALLERY and not c.is_slope() and c.level == lv


## Côté de last qui touche une galerie acceptable.
func _join_side(last: Vector2i, lv: int) -> int:
	for s: int in 4:
		var c: UndergroundNetwork.Cell = net.get_cell(last + UndergroundNetwork.DIRS[s])
		if c != null and _accepts(c, lv):
			return s
	return -1


## Plus court chemin de cases libres depuis start jusqu'à une case voisine d'une galerie du
## niveau lv. Vide si start touche directement le réseau ou si rien n'est atteignable.
func _route(start: Vector2i, lv: int, came: int) -> Array[Vector2i]:
	if net.has(start):
		return []
	if not _routable(start, lv):
		return []
	var prev: Dictionary[Vector2i, Vector2i] = {start: start}
	var queue: Array[Vector2i] = [start]
	var depth: Dictionary[Vector2i, int] = {start: 1}
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if _join_side(at, lv) >= 0:
			var path: Array[Vector2i] = [at]
			while path[0] != start:
				path.insert(0, prev[path[0]])
			return path
		if depth[at] >= tuning.link_max_cells:
			continue
		for s: int in 4:
			var b: Vector2i = at + UndergroundNetwork.DIRS[s]
			if prev.has(b) or net.has(b) or not _routable(b, lv):
				continue
			prev[b] = at
			depth[b] = depth[at] + 1
			queue.append(b)
	return []


## Case libre où une galerie du niveau lv garde sa couche de terre, hors des autres lots (leurs
## sous-sols peuvent être plus bas que celui de la maison reliée).
func _routable(at: Vector2i, lv: int) -> bool:
	if not layout.usable(at):
		return false
	if _other_lot(at):
		return false
	return layout.ground_min(at) - tuning.cover >= net.level_y(lv) + corridor_ceiling + UndergroundLayout.CEIL_T


## La case touche-t-elle un autre lot que celui de la maison reliée ?
func _other_lot(at: Vector2i) -> bool:
	var w: Vector2 = net.to_world(net.cell_center(at))
	for lot: Lot in ctx.all_lots():
		if lot != _lot and lot.distance_outside(w) < net.cell * 0.75:
			return true
	return false


func _hatch(f: Fit) -> MineHatch:
	var h := MineHatch.new()
	h.hole = _to_house(f.lot, _hatch_rect(f, false))
	var full: Rect2 = _to_house(f.lot, _hatch_rect(f, true))
	h.landing = full
	h.room_uid = f.room.uid
	h.level = 0
	h.floor_y = f.plan.levels[0].floor_y
	var dn: Vector2 = Vector2(UndergroundNetwork.DIRS[f.side])
	var dw: Vector2 = net.to_world(dn) - net.to_world(Vector2.ZERO)
	h.dir = (f.lot.to_local(f.lot.center + dw)).normalized()
	return h


## Point monde à la coordonnée a le long de l'escalier, hauteur y.
func _world(f: Fit, a: float, y: float) -> Vector3:
	var p: Vector2 = Vector2(a, f.across) if f.side % 2 == 0 else Vector2(f.across, a)
	var w: Vector2 = net.to_world(p)
	return Vector3(w.x, y, w.y)


func _to_net(lot: Lot, r: Rect2) -> Rect2:
	return _map_rect(r, func(p: Vector2) -> Vector2: return net.to_local(lot.to_world(p)))


func _to_house(lot: Lot, r: Rect2) -> Rect2:
	return _map_rect(r, func(p: Vector2) -> Vector2: return lot.to_local(net.to_world(p)))


## Rectangle aligné transformé par une rotation d'un quart de tour près (coins min / max).
static func _map_rect(r: Rect2, f: Callable) -> Rect2:
	var a: Vector2 = f.call(r.position)
	var b: Vector2 = f.call(r.end)
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (a - b).abs())
