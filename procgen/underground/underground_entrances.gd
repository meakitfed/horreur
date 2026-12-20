class_name UndergroundEntrances
extends RefCounted
## Entrées de mine en surface, d'après les archétypes UndergroundEntranceTypes, depuis un bout de
## galerie :
## - galerie en paroi (PORTAL) : montée couverte (pentes sous la terre), puis une seule case de
##   tranchée PLATE au niveau du terrain qui l'entoure ; le terrain devant la bouche est aplani
##   au niveau du sol (parvis : déblai ou petit remblai), les murs de la tranchée suivent le
##   terrain (UndergroundSurface les coupe à terrain + trench_curb). Seulement là où le terrain
##   descend de lui-même près du sol de la galerie (flanc de colline, creux).
## - puits à échelle (SHAFT) : une case de cul-de-sac dont le centre monte en puits carré jusqu'au
##   terrain (orifice net, margelle de terre), échelle contre la paroi du fond.
## Le terrain est percé au-dessus de la tranchée et du puits (ctx.ground_holes, via le
## constructeur).

## Terre minimale au-dessus d'une pente couverte de la descente (m).
const ENTRANCE_COVER := 0.8
## Espacement minimal entre deux entrées d'un réseau (cases).
const SPACING := 4
## Recul des points de liaison de navigation de part et d'autre de la sortie (m).
const LINK_IN := 0.6
const LINK_OUT := 0.9
## Distance devant la bouche où le terrain est lu pour juger du déblai (m).
const FRONT := 1.5
## Le parvis passe juste sous le sol de la galerie (m) : pas de lèvre de terrain sur le seuil.
const FORECOURT_DROP := 0.05
## Raccord d'un talus au terrain (m).
const MOUND_BLEND := 5.0
## Longueur de raccord du parvis par mètre de déblai (m).
const BLEND_PER_M := 2.2
## Écart maximal du terrain sur la case d'un puits (m) : orifice sur un sol à peu près plat.
const SHAFT_RELIEF := 1.6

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
	# Candidats par archétype : [score, case, côté, chaîne, archétype].
	var by_type: Dictionary[StringName, Array] = {}
	for t: UndergroundEntranceType in UndergroundEntranceTypes.LIST:
		by_type[t.id] = _candidates(t, rng)
	var placed: Array[Vector2i] = []
	var guard: int = count * 4
	while placed.size() < count and guard > 0:
		guard -= 1
		var t: UndergroundEntranceType = _pick_type(by_type, rng)
		if t == null:
			break
		var cands: Array = by_type[t.id]
		while not cands.is_empty():
			var cand: Array = cands.pop_front()
			var at: Vector2i = cand[1]
			var near: bool = false
			for p: Vector2i in placed:
				if absi(p.x - at.x) + absi(p.y - at.y) < SPACING:
					near = true
			if near or not _still_free(cand[3], int(cand[2])):
				continue
			if t.kind == UndergroundEntranceType.Kind.SHAFT:
				_commit_shaft(at, int(cand[2]), cand[3], t)
			else:
				_commit_portal(at, int(cand[2]), cand[3], t)
			placed.append(at)
			break
	# Les monstres n'entrent qu'à pied : sans cave reliée, au moins une galerie en paroi, quitte à
	# creuser plus profond devant la bouche (déblai jusqu'à deep_cut, parvis plus large).
	if net.links.is_empty() and not _has_walkable():
		for t: UndergroundEntranceType in UndergroundEntranceTypes.of_kind(UndergroundEntranceType.Kind.PORTAL):
			for cand: Array in _candidates(t, rng, t.deep_cut):
				if _still_free(cand[3], int(cand[2])):
					_commit_portal(cand[1], int(cand[2]), cand[3], t)
					placed.append(cand[1])
					return placed.size()
	return placed.size()


func _has_walkable() -> bool:
	for e: UndergroundNetwork.Entrance in net.entrances:
		if e.kind != UndergroundEntranceType.Kind.SHAFT:
			return true
	return false


func _candidates(t: UndergroundEntranceType, rng: RandomNumberGenerator, cut: float = -1.0) -> Array:
	var out: Array = []
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.role != UndergroundNetwork.Role.GALLERY or c.is_slope():
			continue
		for s: int in 4:
			if c.mask & (1 << s) != 0 or net.has(at + UndergroundNetwork.DIRS[s]):
				continue
			var chain: Array = _simulate_shaft(at, s, c.level, t) if t.kind == UndergroundEntranceType.Kind.SHAFT else _simulate_portal(at, s, c.level, t, t.max_cut if cut < 0.0 else cut, 0.0 if cut < 0.0 else t.max_mound)
			if not chain.is_empty():
				out.append([chain.size() + rng.randf() * 2.0, at, s, chain, t])
	out.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	return out


## Archétype tiré au poids parmi ceux qui ont encore des candidats (null si aucun).
func _pick_type(by_type: Dictionary[StringName, Array], rng: RandomNumberGenerator) -> UndergroundEntranceType:
	var total: float = 0.0
	for t: UndergroundEntranceType in UndergroundEntranceTypes.LIST:
		if not (by_type[t.id] as Array).is_empty():
			total += t.weight
	if total <= 0.0:
		return null
	var roll: float = rng.randf() * total
	for t: UndergroundEntranceType in UndergroundEntranceTypes.LIST:
		if (by_type[t.id] as Array).is_empty():
			continue
		roll -= t.weight
		if roll <= 0.0:
			return t
	return null


## Galerie en paroi simulée : [[case, rise_dir, niveau, montée, tranchée, remblai]...], vide si
## impossible. Bouche dès que le terrain devant est au niveau du sol (déblai <= max_cut) ;
## sinon on monte en pente couverte (mound : terre ajoutée au-dessus au besoin, en m), ou on
## avance à plat sous une terre assez épaisse.
func _simulate_portal(from: Vector2i, side: int, level: int, t: UndergroundEntranceType, max_cut: float, mound: float = 0.0) -> Array:
	var out: Array = []
	var at: Vector2i = from
	var lv: int = level
	var dir := Vector2(UndergroundNetwork.DIRS[side])
	for _i: int in tuning.entrance_max_cells:
		at += UndergroundNetwork.DIRS[side]
		if net.has(at) or not _clear(at):
			return []
		var y0: float = net.level_y(lv)
		var g_min: float = layout.ground_min(at)
		var front: Vector2 = net.to_world(net.cell_center(at) + dir * (net.cell * 0.5 + FRONT))
		var d: float = ctx.height.sample(front) - y0
		var beyond: Vector2i = at + UndergroundNetwork.DIRS[side]
		var dry: bool = y0 >= ctx.water_level + tuning.entrance_above_water
		if dry and d <= max_cut and d >= -t.max_fill:
			if net.has(beyond) or _exits.has(beyond):
				return []
			out.append([at, side, lv, 0.0, true, 0.0])
			return out
		var climb: float = y0 + net.step + ceiling + UndergroundLayout.CEIL_T + ENTRANCE_COVER - g_min
		if climb <= mound and (d > 0.0 or not dry):
			out.append([at, side, lv, net.step, false, maxf(climb, 0.0)])
			lv += 1
			continue
		var flat: float = y0 + ceiling + UndergroundLayout.CEIL_T + ENTRANCE_COVER - g_min
		if d > max_cut and flat <= mound:
			out.append([at, -1, lv, 0.0, false, maxf(flat, 0.0)])
			continue
		return []
	return []


## Puits simulé : [[case, -1, niveau, 0, faux]], vide si impossible.
func _simulate_shaft(from: Vector2i, side: int, level: int, t: UndergroundEntranceType) -> Array:
	var at: Vector2i = from + UndergroundNetwork.DIRS[side]
	if net.has(at) or not _clear(at):
		return []
	var y0: float = net.level_y(level)
	var g_min: float = layout.ground_min(at)
	var g_max: float = layout.ground_max(at)
	if g_min - y0 < ceiling + UndergroundLayout.CEIL_T + ENTRANCE_COVER or g_max - y0 > t.max_depth:
		return []
	if g_max - g_min > SHAFT_RELIEF or g_min < ctx.water_level + tuning.entrance_above_water:
		return []
	return [[at, -1, level, 0.0, false]]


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


func _commit_portal(from: Vector2i, side: int, chain: Array, t: UndergroundEntranceType) -> void:
	var prev: Vector2i = from
	for step: Array in chain:
		var at: Vector2i = step[0]
		var c: UndergroundNetwork.Cell = net.add(at)
		c.rise_dir = int(step[1])
		c.level = int(step[2])
		c.rise = float(step[3])
		var is_trench: bool = bool(step[4])
		c.role = UndergroundNetwork.Role.TRENCH if is_trench else UndergroundNetwork.Role.ENTRANCE
		if float(step[5]) > 0.0:
			_mound(at, layout.ground_min(at) + float(step[5]))
		net.connect_cells(prev, side)
		prev = at
	var last: UndergroundNetwork.Cell = net.get_cell(prev)
	# La sortie : côté ouvert sans voisin.
	last.mask |= 1 << side
	_exits[prev + UndergroundNetwork.DIRS[side]] = true
	var dir := Vector2(UndergroundNetwork.DIRS[side])
	var edge: Vector2 = net.cell_center(prev) + dir * net.cell * 0.5
	var y_floor: float = net.level_y(last.level)
	_forecourt(edge, dir, y_floor - FORECOURT_DROP, t)
	last.ground_top = layout.ground_max(prev) + tuning.trench_curb
	var e := UndergroundNetwork.Entrance.new()
	e.cell = prev
	e.side = side
	e.type = t.id
	e.kind = UndergroundEntranceType.Kind.PORTAL
	var pin: Vector2 = net.to_world(edge - dir * LINK_IN)
	var pout: Vector2 = net.to_world(edge + dir * LINK_OUT)
	e.inside = Vector3(pin.x, y_floor, pin.y)
	e.outside = Vector3(pout.x, ctx.height.sample(pout), pout.y)
	net.entrances.append(e)


func _commit_shaft(from: Vector2i, side: int, chain: Array, t: UndergroundEntranceType) -> void:
	var at: Vector2i = chain[0][0]
	var c: UndergroundNetwork.Cell = net.add(at)
	c.level = int(chain[0][2])
	c.role = UndergroundNetwork.Role.ENTRANCE
	c.shaft = t.shaft_half
	c.timbered = false
	c.ground_top = layout.ground_max(at) + t.collar
	net.connect_cells(from, side)
	_exits[at + UndergroundNetwork.DIRS[side]] = true
	var dir := Vector2(UndergroundNetwork.DIRS[side])
	var center: Vector2 = net.cell_center(at)
	var e := UndergroundNetwork.Entrance.new()
	e.cell = at
	e.side = -1
	e.type = t.id
	e.kind = UndergroundEntranceType.Kind.SHAFT
	var pin: Vector2 = net.to_world(center)
	var pout: Vector2 = net.to_world(center + dir * (t.shaft_half + 1.0))
	e.inside = Vector3(pin.x, net.level_y(c.level), pin.y)
	e.outside = Vector3(pout.x, ctx.height.sample(pout), pout.y)
	net.entrances.append(e)


## Talus au-dessus d'une descente : terrain monté à au moins y sur la case at, raccordé en
## douceur (MOUND_BLEND) : la galerie garde sa couche de terre.
func _mound(at: Vector2i, y: float) -> void:
	var g: MapGrid = ctx.height
	var half: float = net.cell * 0.5
	var center: Vector2 = net.cell_center(at)
	var reach: float = half + MOUND_BLEND
	var wc: Vector2 = net.to_world(center)
	var r: Rect2i = g.index_rect(Rect2(wc - Vector2.ONE * reach * 1.42, Vector2.ONE * reach * 2.84))
	for j: int in range(r.position.y, r.end.y + 1):
		for i: int in range(r.position.x, r.end.x + 1):
			if i < 0 or j < 0 or i >= g.res or j >= g.res:
				continue
			var l: Vector2 = (net.to_local(g.world_of(i, j)) - center).abs()
			var out: float = maxf(maxf(l.x, l.y) - half, 0.0)
			if out >= MOUND_BLEND:
				continue
			var k: float = 1.0 - smoothstep(0.0, MOUND_BLEND, out)
			var idx: int = g.index(i, j)
			g.data[idx] = maxf(g.data[idx], lerpf(g.data[idx], y, k))


## Parvis devant une bouche : terrain mis à la hauteur y (déblai ou remblai) sur un demi-disque
## devant le bord edge (repère du réseau), raccordé au terrain naturel en douceur.
func _forecourt(edge: Vector2, dir: Vector2, y: float, t: UndergroundEntranceType) -> void:
	var g: MapGrid = ctx.height
	var c: Vector2 = net.to_world(edge + dir * t.forecourt_radius * 0.6)
	# Raccord assez long pour rester praticable (pente <= ~25°) même après un grand déblai.
	var depth: float = absf(ctx.height.sample(c) - y)
	var outer: float = t.forecourt_radius + maxf(t.forecourt_blend, depth * BLEND_PER_M)
	var r: Rect2i = g.index_rect(Rect2(c - Vector2.ONE * outer, Vector2.ONE * outer * 2.0))
	for j: int in range(r.position.y, r.end.y + 1):
		for i: int in range(r.position.x, r.end.x + 1):
			if i < 0 or j < 0 or i >= g.res or j >= g.res:
				continue
			var w: Vector2 = g.world_of(i, j)
			var d: float = w.distance_to(c)
			if d >= outer:
				continue
			var k: float = 1.0 - smoothstep(t.forecourt_radius, outer, d)
			var idx: int = g.index(i, j)
			g.data[idx] = lerpf(g.data[idx], y, k)
