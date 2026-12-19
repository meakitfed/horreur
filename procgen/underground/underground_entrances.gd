class_name UndergroundEntrances
extends RefCounted
## Entrées de mine en surface : depuis un bout de galerie, une descente part vers l'extérieur
## (pentes couvertes tant qu'il reste de la terre au-dessus du plafond), puis une tranchée à
## ciel ouvert qui remonte jusqu'au terrain. Le terrain est percé au-dessus de la tranchée
## (ctx.ground_holes) ; ses murs dépassent du sol de trench_curb.

## Terre minimale au-dessus d'une pente couverte de la descente (m).
const ENTRANCE_COVER := 0.8
## Espacement minimal entre deux entrées d'un réseau (cases).
const SPACING := 4
## Recul des points de liaison de navigation de part et d'autre de la sortie (m).
const LINK_IN := 0.6
const LINK_OUT := 0.9

var net: UndergroundNetwork
var tuning: UndergroundTuning
var ctx: GenContext
var layout: UndergroundLayout
var ceiling: float = 2.0
## Cases juste devant les sorties (rien ne s'y pose : la sortie donnerait dans une case).
var _exits: Dictionary[Vector2i, bool] = {}


func _init(p_layout: UndergroundLayout, p_ceiling: float) -> void:
	layout = p_layout
	net = p_layout.net
	tuning = p_layout.tuning
	ctx = p_layout.ctx
	ceiling = p_ceiling


## Ajoute jusqu'à count entrées. Renvoie le nombre posé.
func add(count: int, rng: RandomNumberGenerator) -> int:
	var cands: Array[Array] = []
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.role != UndergroundNetwork.Role.GALLERY or c.is_slope():
			continue
		for s: int in 4:
			if c.mask & (1 << s) == 0 and not net.has(at + UndergroundNetwork.DIRS[s]):
				var chain: Array = _simulate(at, s, c.level)
				if not chain.is_empty():
					cands.append([chain.size() + rng.randf() * 2.0, at, s, chain])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var placed: Array[Vector2i] = []
	for cand: Array in cands:
		if placed.size() >= count:
			break
		var at: Vector2i = cand[1]
		var near: bool = false
		for p: Vector2i in placed:
			if absi(p.x - at.x) + absi(p.y - at.y) < SPACING:
				near = true
		if near or not _still_free(cand[3], int(cand[2])):
			continue
		_commit(at, int(cand[2]), cand[3])
		placed.append(at)
	return placed.size()


## Descente simulée : [[at, rise_dir, level, rise, trench]...], vide si elle ne sort pas.
func _simulate(from: Vector2i, side: int, level: int) -> Array:
	var out: Array = []
	var at: Vector2i = from
	var lv: int = level
	var trench: bool = false
	for _i: int in tuning.entrance_max_cells:
		at += UndergroundNetwork.DIRS[side]
		if net.has(at) or not _clear(at):
			return []
		var y0: float = net.level_y(lv)
		if not trench and layout.ground_min(at) - ENTRANCE_COVER >= y0 + net.step + ceiling + UndergroundLayout.CEIL_T:
			out.append([at, side, lv, net.step, false])
			lv += 1
			continue
		trench = true
		var exit: Vector2 = net.to_world(net.cell_center(at) + Vector2(UndergroundNetwork.DIRS[side]) * net.cell * 0.5)
		var h_exit: float = ctx.height.sample(exit)
		if h_exit - y0 <= tuning.trench_max_rise:
			var beyond: Vector2i = at + UndergroundNetwork.DIRS[side]
			if h_exit < ctx.water_level + tuning.entrance_above_water or net.has(beyond) or _exits.has(beyond):
				return []
			out.append([at, side, lv, maxf(h_exit - y0, 0.0), true])
			return out
		out.append([at, side, lv, net.step, true])
		lv += 1
	return []


## Case de descente : libre, loin des routes et des lots.
func _clear(at: Vector2i) -> bool:
	if _exits.has(at) or not layout.usable(at) or layout.under_lot(at, tuning.entrance_clearance):
		return false
	var w: Vector2 = net.to_world(net.cell_center(at))
	return ctx.roads.edge_distance(w, net.cell * 2.0) > net.cell * 0.75 + tuning.entrance_clearance


func _still_free(chain: Array, side: int) -> bool:
	for step: Array in chain:
		if net.has(step[0] as Vector2i) or _exits.has(step[0] as Vector2i):
			return false
	var beyond: Vector2i = (chain.back()[0] as Vector2i) + UndergroundNetwork.DIRS[side]
	return not net.has(beyond) and not _exits.has(beyond)


func _commit(from: Vector2i, side: int, chain: Array) -> void:
	var prev: Vector2i = from
	for step: Array in chain:
		var at: Vector2i = step[0]
		var c: UndergroundNetwork.Cell = net.add(at)
		c.rise_dir = int(step[1])
		c.level = int(step[2])
		c.rise = float(step[3])
		var is_trench: bool = bool(step[4])
		c.role = UndergroundNetwork.Role.TRENCH if is_trench else UndergroundNetwork.Role.ENTRANCE
		if is_trench:
			c.ground_top = layout.ground_max(at) + tuning.trench_curb
		net.connect_cells(prev, side)
		prev = at
	var last: UndergroundNetwork.Cell = net.get_cell(prev)
	# La sortie : côté ouvert sans voisin.
	last.mask |= 1 << side
	_exits[prev + UndergroundNetwork.DIRS[side]] = true
	var e := UndergroundNetwork.Entrance.new()
	e.cell = prev
	e.side = side
	var dir := Vector2(UndergroundNetwork.DIRS[side])
	var edge: Vector2 = net.cell_center(prev) + dir * net.cell * 0.5
	var y_top: float = net.level_y(last.level) + last.rise
	var pin: Vector2 = net.to_world(edge - dir * LINK_IN)
	var pout: Vector2 = net.to_world(edge + dir * LINK_OUT)
	e.inside = Vector3(pin.x, y_top - last.rise * LINK_IN / net.cell, pin.y)
	e.outside = Vector3(pout.x, ctx.height.sample(pout), pout.y)
	net.entrances.append(e)
