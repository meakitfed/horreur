class_name UndergroundLayout
extends RefCounted
## Croissance des galeries d'un réseau (données seules, déterministe) : arbre de couloirs depuis
## une case de départ (bouts ouverts prolongés tout droit, tournés ou ramifiés), pentes entre
## niveaux, salles, puis boucles entre galeries voisines. Fixe ensuite la hauteur du niveau 0
## (UndergroundNetwork.y_ref) pour que tout plafond reste sous le terrain (et sous les sous-sols).

## Épaisseur du plafond (m), comptée dans la terre au-dessus.
const CEIL_T := 0.3
## Points d'échantillonnage du terrain par côté de case (hauteur minimale).
const SAMPLES := 3

var net: UndergroundNetwork
var tuning: UndergroundTuning
var ctx: GenContext
var rng: RandomNumberGenerator
## Cases interdites en plus (réservées à un escalier de cave...) : at -> true.
var reserved: Dictionary[Vector2i, bool] = {}
## Centres monde des cases des réseaux déjà posés (pas de chevauchement entre réseaux).
var taken: Array[Vector2] = []
## Hauteur du terrain au départ (borne du relief).
var h_start: float = 0.0
## Case de départ (jamais retirée : l'escalier de la première cave y aboutit).
var _start := Vector2i.ZERO

## Profils par rang : demi-largeur min / max, plafond min / max, voûte, chance de boisage.
const PROFILES: Array[Array] = [
	[1.55, 1.85, 2.75, 3.05, 0.35, 0.12],
	[1.35, 1.5, 2.45, 2.65, 0.3, 0.2],
	[1.25, 1.32, 2.3, 2.4, 0.25, 0.3],
]


func _init(p_net: UndergroundNetwork, p_tuning: UndergroundTuning, p_ctx: GenContext, p_rng: RandomNumberGenerator) -> void:
	net = p_net
	tuning = p_tuning
	ctx = p_ctx
	rng = p_rng


## Fait pousser target cases depuis start, premier couloir vers first_side. Renvoie le nombre posé.
## Chaque bout ouvert porte un rang (0 = galerie principale, large) : un embranchement est d'un
## rang plus étroit. Des salles (archétypes UndergroundRoomTypes) sont posées de temps en temps.
func grow(start: Vector2i, first_side: int, target: int) -> int:
	h_start = ground_min(start)
	if not usable(start):
		return 0
	_start = start
	profile(net.add(start), 0)
	var placer := UndergroundRoomPlacer.new(self)
	var ends: Array[Vector2i] = [Vector2i(start.x, start.y)]
	var sides: Array[int] = [first_side]
	var ranks: Array[int] = [0]
	if rng.randf() < 0.5:
		ends.append(start)
		sides.append((first_side + 2) % 4)
		ranks.append(0)
	var guard: int = target * 12
	while net.cells.size() < target and not ends.is_empty() and guard > 0:
		guard -= 1
		# Surtout le dernier bout (longues galeries), parfois un ancien (ramifications).
		var k: int = ends.size() - 1 if rng.randf() < 0.7 else rng.randi_range(0, ends.size() - 1)
		var a: Vector2i = ends[k]
		var side: int = sides[k]
		var rank: int = ranks[k]
		ends.remove_at(k)
		sides.remove_at(k)
		ranks.remove_at(k)
		var b: Vector2i = a + UndergroundNetwork.DIRS[side]
		if net.has(b) or not usable(b):
			continue
		var from: UndergroundNetwork.Cell = net.get_cell(a)
		var lv: int = side_level(from, side)
		if not from.room and not from.is_slope() and net.cells.size() > 3 and rng.randf() < tuning.room_chance:
			var exits: Array[Vector4i] = []
			if placer.stamp(b, side, lv, rank, exits):
				net.connect_cells(a, side)
				for e: Vector4i in exits:
					ends.append(Vector2i(e.x, e.y))
					sides.append(e.z)
					ranks.append(e.w)
				continue
		var c: UndergroundNetwork.Cell = net.add(b)
		c.level = lv
		profile(c, rank)
		var straight_ok: bool = from.open_count() <= 1 or from.mask & (1 << ((side + 2) % 4)) != 0
		if straight_ok and not from.room and rng.randf() < tuning.slope_chance:
			_make_slope(c, side, lv)
		net.connect_cells(a, side)
		for s: Vector2i in _next_sides(c, side, rank):
			ends.append(b)
			sides.append(s.x)
			ranks.append(s.y)
	_flatten_dead_slopes()
	_prune_stubs()
	placer.ensure_room()
	placer.dead_end_rooms(_start)
	_add_loops()
	return net.cells.size()


## Profil d'une galerie de rang rank (largeur, hauteur, voûte, boisage), un peu varié par case.
func profile(c: UndergroundNetwork.Cell, rank: int) -> void:
	var r: int = clampi(rank, 0, PROFILES.size() - 1)
	var p: Array = PROFILES[r]
	c.rank = r
	c.hw = rng.randf_range(float(p[0]), float(p[1]))
	c.ceil = rng.randf_range(float(p[2]), float(p[3]))
	c.arch = float(p[4])
	c.timbered = rng.randf() < float(p[5])


## Bouts de galerie d'une seule case piqués sur un croisement : retirés (rien ne justifie
## une niche de 6 m). Les longs culs-de-sac restent (et peuvent devenir des fronts de taille).
func _prune_stubs() -> void:
	for at: Vector2i in sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if at == _start or c.room or c.is_slope() or c.open_count() != 1:
			continue
		var side: int = 0
		for s: int in 4:
			if c.mask & (1 << s):
				side = s
		var nb: UndergroundNetwork.Cell = net.get_cell(at + UndergroundNetwork.DIRS[side])
		if nb == null or nb.room or nb.open_count() < 3:
			continue
		nb.mask &= ~(1 << ((side + 2) % 4))
		net.cells.erase(at)


## Une pente en bout de galerie (croissance arrêtée juste après) redevient une case plate.
func _flatten_dead_slopes() -> void:
	for at: Vector2i in sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if not c.is_slope() or c.open_count() != 1:
			continue
		for s: int in 4:
			if c.mask & (1 << s):
				c.level = side_level(c, s)
		c.rise_dir = -1
		c.rise = 0.0


## Niveau du sol au côté side d'une case (une pente ne s'ouvre que sur son axe).
static func side_level(c: UndergroundNetwork.Cell, side: int) -> int:
	if c.rise_dir >= 0 and side == c.rise_dir:
		return c.level + 1
	return c.level


func _make_slope(c: UndergroundNetwork.Cell, side: int, lv: int) -> void:
	var down: bool = rng.randf() < 0.6
	if down and lv - 1 >= -tuning.max_depth_levels:
		c.level = lv - 1
		c.rise_dir = (side + 2) % 4
	elif lv + 1 <= 0:
		c.level = lv
		c.rise_dir = side
	else:
		return
	c.rise = tuning.level_step


## Côtés suivants (x) et leur rang (y) : tout droit ou tourner, parfois un embranchement plus étroit.
func _next_sides(c: UndergroundNetwork.Cell, came: int, rank: int) -> Array[Vector2i]:
	if c.is_slope():
		return [Vector2i(came, rank)]
	var out: Array[Vector2i] = []
	if rng.randf() < tuning.straight_chance:
		out.append(Vector2i(came, rank))
	else:
		out.append(Vector2i((came + (1 if rng.randf() < 0.5 else 3)) % 4, rank))
	if rng.randf() < tuning.branch_chance:
		var s: int = (came + (1 if rng.randf() < 0.5 else 3)) % 4
		if s != out[0].x:
			out.append(Vector2i(s, mini(rank + 1, PROFILES.size() - 1)))
	return out


## Boucles : relie des galeries voisines plates, au même niveau, pas encore reliées.
func _add_loops() -> void:
	var keys: Array[Vector2i] = sorted_keys(net)
	for a: Vector2i in keys:
		var ca: UndergroundNetwork.Cell = net.get_cell(a)
		if ca.is_slope() or ca.role != UndergroundNetwork.Role.GALLERY:
			continue
		for side: int in [0, 1]:
			var b: Vector2i = a + UndergroundNetwork.DIRS[side]
			var cb: UndergroundNetwork.Cell = net.get_cell(b)
			if cb == null or cb.is_slope() or cb.role != UndergroundNetwork.Role.GALLERY:
				continue
			if cb.level != ca.level or ca.mask & (1 << side) != 0:
				continue
			if rng.randf() < tuning.loop_chance:
				net.connect_cells(a, side)


## Case utilisable : dans la carte, relief borné, pas réservée ni sous un autre réseau.
func usable(at: Vector2i) -> bool:
	if reserved.has(at):
		return false
	var w: Vector2 = net.to_world(net.cell_center(at))
	var lim: float = ctx.map_size * 0.5 - tuning.map_margin
	if absf(w.x) > lim or absf(w.y) > lim:
		return false
	for p: Vector2 in taken:
		if p.distance_squared_to(w) < tuning.cell * tuning.cell * 2.0:
			return false
	return ground_min(at) >= h_start - tuning.max_relief


## Hauteur minimale du terrain sur une case.
func ground_min(at: Vector2i) -> float:
	return _ground(at, true)


func ground_max(at: Vector2i) -> float:
	return _ground(at, false)


func _ground(at: Vector2i, lowest: bool) -> float:
	var c: Vector2 = net.cell_center(at)
	var out: float = INF if lowest else -INF
	var half: float = net.cell * 0.5
	for i: int in SAMPLES:
		for j: int in SAMPLES:
			var o := Vector2(lerpf(-half, half, i / float(SAMPLES - 1)), lerpf(-half, half, j / float(SAMPLES - 1)))
			var h: float = ctx.height.sample(net.to_world(c + o))
			out = minf(out, h) if lowest else maxf(out, h)
	return out


## La case touche-t-elle un lot (où un sous-sol peut exister) ?
func under_lot(at: Vector2i, margin: float = 0.0) -> bool:
	var w: Vector2 = net.to_world(net.cell_center(at))
	var reach: float = net.cell * 0.75 + margin
	for lot: Lot in ctx.all_lots():
		if lot.distance_outside(w) < reach:
			return true
	return false


## Niveau 0 : le plus haut possible avec cover de terre sur chaque plafond de galerie (plafond
## de la case, plus haut dans les salles ; le relief des voûtes reste sous CEIL_T).
func fix_height() -> void:
	var y: float = INF
	for at: Vector2i in net.cells:
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		var top: float = ground_min(at) - tuning.cover - c.ceil - CEIL_T
		if under_lot(at):
			top -= tuning.basement_allowance
		var above: float = c.level * tuning.level_step + (c.rise if c.is_slope() else 0.0)
		y = minf(y, top - above)
	net.y_ref = y


static func sorted_keys(n: UndergroundNetwork) -> Array[Vector2i]:
	var keys: Array[Vector2i] = n.cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	return keys
