extends GenStep
## Réseau routier : rues internes des établissements, puis routes qui relient les
## établissements (arbre couvrant minimal + une boucle), tracées par A* sur une grille
## qui évite pentes, eau et lots, et qui réutilise les routes déjà posées.
## Type de chaussée par point selon le biome : bâti -> pavé/béton, champ -> gravier, sinon terre.
## La chaussée est lissée en hauteur, gardée hors de l'eau, puis creusée dans la heightmap.

const ASTAR_CELL := 4.0
const STEP := 2.0 ## espacement des points d'une route
const ROAD_WIDTH := 4.0
const STREET_WIDTH: Array[float] = [4.0, 4.5, 5.0] ## par Settlement.Kind
const SHOULDER := 3.5 ## raccord au terrain au-delà du bord
const DRY := 0.35 ## hauteur minimale de chaussée au-dessus de l'eau

var _astar := AStarGrid2D.new()


func id() -> String:
	return "roads"


func run(ctx: GenContext, _out: Node3D) -> void:
	var rng: RandomNumberGenerator = ctx.rng(id())
	var lot_mask: PackedByteArray = _lot_mask(ctx)
	for s: Settlement in ctx.settlements:
		for street: PackedVector2Array in s.streets:
			var p := RoadNetwork.RoadPath.new()
			p.points = _resample(street)
			p.width = STREET_WIDTH[s.kind]
			p.from_settlement = s.id
			p.to_settlement = s.id
			_finish(ctx, p, lot_mask)
	_setup_astar(ctx)
	for e: Vector2i in _links(ctx, rng):
		var a: Settlement = ctx.settlements[e.x]
		var b: Settlement = ctx.settlements[e.y]
		var pa: Vector2 = _nearest_anchor(a, b.center)
		var pb: Vector2 = _nearest_anchor(b, pa)
		var pts: PackedVector2Array = _route(ctx, pa, pb)
		if pts.is_empty():
			continue
		var p := RoadNetwork.RoadPath.new()
		p.points = pts
		p.width = ROAD_WIDTH
		p.from_settlement = a.id
		p.to_settlement = b.id
		_finish(ctx, p, lot_mask)
		await ctx.checkpoint()


# ---------------------------------------------------------------------------
# Graphe : arbre couvrant minimal (Prim) + la plus courte arête restante
# ---------------------------------------------------------------------------

func _links(ctx: GenContext, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var n: int = ctx.settlements.size()
	var links: Array[Vector2i] = []
	if n < 2:
		return links
	var in_tree: Array[bool] = []
	in_tree.resize(n)
	in_tree.fill(false)
	# On part du plus gros établissement : les routes convergent vers lui.
	var start: int = 0
	for i: int in n:
		if ctx.settlements[i].kind > ctx.settlements[start].kind:
			start = i
	in_tree[start] = true
	for added: int in n - 1:
		var best := Vector2i(-1, -1)
		var best_d: float = INF
		for i: int in n:
			if not in_tree[i]:
				continue
			for j: int in n:
				if in_tree[j]:
					continue
				var d: float = ctx.settlements[i].center.distance_to(ctx.settlements[j].center)
				if d < best_d:
					best_d = d
					best = Vector2i(i, j)
		in_tree[best.y] = true
		links.append(best)
	# Une boucle : la plus courte paire non reliée, si elle n'est pas trop longue.
	var extra := Vector2i(-1, -1)
	var extra_d: float = INF
	for i: int in n:
		for j: int in range(i + 1, n):
			if links.has(Vector2i(i, j)) or links.has(Vector2i(j, i)):
				continue
			var d: float = ctx.settlements[i].center.distance_to(ctx.settlements[j].center)
			if d < extra_d:
				extra_d = d
				extra = Vector2i(i, j)
	if extra.x >= 0 and extra_d < 170.0 and rng.randf() < 0.75:
		links.append(extra)
	return links


func _nearest_anchor(s: Settlement, target: Vector2) -> Vector2:
	var best: Vector2 = s.center
	var best_d: float = INF
	for a: Vector2 in s.anchors:
		if a.distance_to(target) < best_d:
			best_d = a.distance_to(target)
			best = a
	return best


# ---------------------------------------------------------------------------
# Tracé A*
# ---------------------------------------------------------------------------

func _setup_astar(ctx: GenContext) -> void:
	var n: int = int(ctx.map_size / ASTAR_CELL)
	_astar.region = Rect2i(0, 0, n, n)
	_astar.cell_size = Vector2(ASTAR_CELL, ASTAR_CELL)
	_astar.offset = ctx.height.origin + Vector2(ASTAR_CELL, ASTAR_CELL) * 0.5
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	_astar.update()
	var edge: float = ctx.map_size * 0.5 - 40.0
	var lots: Array[Lot] = ctx.all_lots()
	for j: int in n:
		for i: int in n:
			var c: Vector2 = _astar.offset + Vector2(i, j) * ASTAR_CELL
			if absf(c.x) > edge or absf(c.y) > edge:
				_astar.set_point_solid(Vector2i(i, j))
				continue
			var blocked: bool = false
			for lot: Lot in lots:
				if lot.contains(c, 2.5):
					blocked = true
					break
			if blocked:
				_astar.set_point_solid(Vector2i(i, j))
				continue
			var h: float = ctx.height.sample(c)
			var slope: float = 0.0
			for d: Vector2 in [Vector2(ASTAR_CELL, 0), Vector2(0, ASTAR_CELL)]:
				slope = maxf(slope, absf(ctx.height.sample(c + d) - ctx.height.sample(c - d)) / (2.0 * ASTAR_CELL))
			var cost: float = 1.0 + slope * slope * 60.0
			if h < ctx.water_level + DRY:
				cost += 6.0
			_astar.set_point_weight_scale(Vector2i(i, j), cost)


func _cell_of(p: Vector2) -> Vector2i:
	var g: Vector2 = (p - _astar.offset) / ASTAR_CELL
	return Vector2i(clampi(roundi(g.x), 0, _astar.region.size.x - 1), clampi(roundi(g.y), 0, _astar.region.size.y - 1))


func _route(ctx: GenContext, a: Vector2, b: Vector2) -> PackedVector2Array:
	var ca: Vector2i = _cell_of(a)
	var cb: Vector2i = _cell_of(b)
	# Les extrémités peuvent toucher la marge d'un lot : on les libère pour ce tracé.
	var was_a: bool = _astar.is_point_solid(ca)
	var was_b: bool = _astar.is_point_solid(cb)
	_astar.set_point_solid(ca, false)
	_astar.set_point_solid(cb, false)
	var cells: Array[Vector2i] = _astar.get_id_path(ca, cb)
	_astar.set_point_solid(ca, was_a)
	_astar.set_point_solid(cb, was_b)
	if cells.is_empty():
		return PackedVector2Array()
	var raw := PackedVector2Array([a])
	for k: int in range(1, cells.size() - 1):
		raw.append(_astar.offset + Vector2(cells[k]) * ASTAR_CELL)
	raw.append(b)
	# Les routes suivantes préfèrent réutiliser celle-ci.
	for c: Vector2i in cells:
		_astar.set_point_weight_scale(c, minf(_astar.get_point_weight_scale(c), 0.35))
	return _resample(_chaikin(_chaikin(raw)))


func _chaikin(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector2Array([pts[0]])
	for i: int in pts.size() - 1:
		out.append(pts[i].lerp(pts[i + 1], 0.25))
		out.append(pts[i].lerp(pts[i + 1], 0.75))
	out.append(pts[pts.size() - 1])
	return out


func _resample(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	var carry: float = 0.0
	for i: int in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		var t: float = STEP - carry
		while t < seg:
			out.append(a.lerp(b, t / seg))
			t += STEP
		carry = seg - (t - STEP)
	if out[out.size() - 1].distance_to(pts[pts.size() - 1]) > 0.3:
		out.append(pts[pts.size() - 1])
	else:
		out[out.size() - 1] = pts[pts.size() - 1]
	return out


# ---------------------------------------------------------------------------
# Profil, type de chaussée, creusement
# ---------------------------------------------------------------------------

func _finish(ctx: GenContext, p: RoadNetwork.RoadPath, lot_mask: PackedByteArray) -> void:
	var n: int = p.points.size()
	var h := PackedFloat32Array()
	h.resize(n)
	for i: int in n:
		h[i] = ctx.height.sample(p.points[i])
	for pass_i: int in 3:
		h = _smooth(h, 6)
	var kinds := PackedByteArray()
	kinds.resize(n)
	for i: int in n:
		h[i] = maxf(h[i], ctx.water_level + DRY)
		kinds[i] = _kind_at(ctx, p.points[i])
	p.heights = h
	p.kinds = _majority(kinds, 6)
	ctx.roads.add_path(p)
	_carve(ctx, p, lot_mask)


func _smooth(v: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(v.size())
	for i: int in v.size():
		var sum: float = 0.0
		var cnt: int = 0
		for k: int in range(maxi(i - radius, 0), mini(i + radius, v.size() - 1) + 1):
			sum += v[k]
			cnt += 1
		out[i] = sum / cnt
	return out


func _kind_at(ctx: GenContext, p: Vector2) -> int:
	var w: PackedFloat32Array = ctx.biomes.weights_at(p)
	if w[BiomeMap.Biome.BUILT] > 0.4:
		return RoadNetwork.Kind.PAVED
	if w[BiomeMap.Biome.FIELD] > w[BiomeMap.Biome.FOREST] + w[BiomeMap.Biome.MARSH]:
		return RoadNetwork.Kind.GRAVEL
	return RoadNetwork.Kind.DIRT


## Filtre majoritaire : évite qu'une route change de type sur quelques mètres.
func _majority(kinds: PackedByteArray, radius: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(kinds.size())
	for i: int in kinds.size():
		var votes: Array[int] = [0, 0, 0]
		for k: int in range(maxi(i - radius, 0), mini(i + radius, kinds.size() - 1) + 1):
			votes[kinds[k]] += 1
		out[i] = votes.find(votes.max())
	return out


## Creuse/remblaie le terrain vers la chaussée (sans toucher aux lots).
func _carve(ctx: GenContext, p: RoadNetwork.RoadPath, lot_mask: PackedByteArray) -> void:
	var g: MapGrid = ctx.height
	var hw: float = p.width * 0.5
	var reach: float = hw + SHOULDER
	var best_d := {}
	var target := {}
	for s: int in p.points.size() - 1:
		var a: Vector2 = p.points[s]
		var b: Vector2 = p.points[s + 1]
		var ab: Vector2 = b - a
		var len2: float = maxf(ab.length_squared(), 1e-6)
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(reach)
		var ir: Rect2i = g.index_rect(box)
		for j: int in range(ir.position.y, ir.end.y + 1):
			for i: int in range(ir.position.x, ir.end.x + 1):
				var k: int = j * g.res + i
				if lot_mask[k] != 0:
					continue
				var q: Vector2 = g.world_of(i, j)
				var t: float = clampf((q - a).dot(ab) / len2, 0.0, 1.0)
				var d: float = q.distance_to(a + ab * t)
				if d < reach and d < best_d.get(k, INF):
					best_d[k] = d
					target[k] = lerpf(p.heights[s], p.heights[s + 1], t)
	var h: PackedFloat32Array = g.data
	for k: int in best_d:
		var d: float = best_d[k]
		var w: float = 1.0 - smoothstep(hw + 0.3, reach, d)
		h[k] = lerpf(h[k], target[k], w)


func _lot_mask(ctx: GenContext) -> PackedByteArray:
	var g: MapGrid = ctx.height
	var mask := PackedByteArray()
	mask.resize(g.res * g.res)
	for lot: Lot in ctx.all_lots():
		var ir: Rect2i = g.index_rect(lot.bounds())
		for j: int in range(ir.position.y, ir.end.y + 1):
			for i: int in range(ir.position.x, ir.end.x + 1):
				if lot.contains(g.world_of(i, j)):
					mask[j * g.res + i] = 1
	return mask
