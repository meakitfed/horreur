extends GenStep
## Établissements : un village, des hameaux et des maisons isolées, posés sur des sites
## assez plats et hors de l'eau. Chaque établissement reçoit ses lots (orientés vers la rue)
## et ses rues ; les lots sont aplanis dans la hauteur ; la zone bâtie est peinte dans les biomes.

const PLAN: Array[int] = [
	Settlement.Kind.VILLAGE,
	Settlement.Kind.HAMLET, Settlement.Kind.HAMLET,
	Settlement.Kind.ISOLATED, Settlement.Kind.ISOLATED, Settlement.Kind.ISOLATED, Settlement.Kind.ISOLATED,
]
const RADIUS: Array[float] = [14.0, 26.0, 44.0] ## par Kind
const STREET_LEN: Array[float] = [0.0, 40.0, 76.0]
const SLOTS: Array[Array] = [[], [-10.0, 10.0], [-28.0, -9.5, 9.5, 28.0]]
const MIN_LOTS: Array[int] = [1, 2, 4]
const STREET_HALF := 2.5
const VERGE := 1.5
const FLATTEN_FALLOFF := 6.0
const FALLOFF_VARIATION := 0.6 ## le fondu s'allonge jusqu'à +60 % selon l'endroit du bord
const EDGE_BULGE := 2.5 ## débord maximal (m) du replat hors du rectangle du lot
const EDGE_KEEP_OUT := 60.0 ## distance minimale au bord de la carte
const DRY_MARGIN := 0.7 ## un lot reste au moins à cette hauteur au-dessus de l'eau


func id() -> String:
	return "settlements"


func run(ctx: GenContext, _out: Node3D) -> void:
	var rng: RandomNumberGenerator = ctx.rng(id())
	for kind: int in PLAN:
		for attempt: int in 6:
			var site: Vector2 = _find_site(ctx, rng, kind)
			if site.is_finite():
				var s: Settlement = _layout(ctx, rng, kind, site)
				if s != null:
					s.id = ctx.settlements.size()
					for i: int in s.lots.size():
						s.lots[i].settlement = s.id
						s.lots[i].house_seed = ctx.seed_for("house/%d/%d" % [s.id, i]) % 1000000
					ctx.settlements.append(s)
					break
	_flatten_lots(ctx)
	_paint_biomes(ctx)


# ---------------------------------------------------------------------------
# Choix du site
# ---------------------------------------------------------------------------

func _find_site(ctx: GenContext, rng: RandomNumberGenerator, kind: int) -> Vector2:
	var r: float = RADIUS[kind]
	var lim: float = ctx.map_size * 0.5 - EDGE_KEEP_OUT - r * 0.5
	var best := Vector2(INF, INF)
	var best_score: float = -INF
	for i: int in 160:
		var c := Vector2(rng.randf_range(-lim, lim), rng.randf_range(-lim, lim))
		var ok: bool = true
		for s: Settlement in ctx.settlements:
			if c.distance_to(s.center) < r + s.radius + 30.0:
				ok = false
				break
		if not ok:
			continue
		var lo: float = INF
		var hi: float = -INF
		for k: int in 13:
			var p: Vector2 = c
			if k > 0:
				p += Vector2.from_angle(TAU * k / 12.0) * r * (0.45 if k % 2 == 0 else 0.85)
			var h: float = ctx.height.sample(p)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		if lo < ctx.water_level + DRY_MARGIN:
			continue
		var forest: float = ctx.biomes.weight(BiomeMap.Biome.FOREST, c)
		var field: float = ctx.biomes.weight(BiomeMap.Biome.FIELD, c)
		var pref: float = forest if kind == Settlement.Kind.ISOLATED else (field if kind == Settlement.Kind.VILLAGE else 0.5)
		var score: float = pref * 2.0 - (hi - lo) * 0.6 + rng.randf() * 0.6
		if score > best_score:
			best_score = score
			best = c
	return best


# ---------------------------------------------------------------------------
# Lots et rues
# ---------------------------------------------------------------------------

func _layout(ctx: GenContext, rng: RandomNumberGenerator, kind: int, c: Vector2) -> Settlement:
	var s := Settlement.new()
	s.kind = kind
	s.center = c
	s.radius = RADIUS[kind]
	if kind == Settlement.Kind.ISOLATED:
		var lot := Lot.new()
		lot.center = c
		lot.yaw = rng.randf() * TAU
		if not _lot_ok(ctx, lot):
			return null
		lot.height = _lot_height(ctx, lot)
		s.lots.append(lot)
		s.anchors.append(lot.frontage(5.0))
		return s

	# Rue droite, orientée selon la pente la plus faible parmi quelques directions.
	var length: float = STREET_LEN[kind]
	var base_angle: float = rng.randf() * PI
	var dir := Vector2.RIGHT
	var best_range: float = INF
	for k: int in 6:
		var d: Vector2 = Vector2.from_angle(base_angle + PI * k / 6.0)
		var a: float = ctx.height.sample(c - d * length * 0.5)
		var b: float = ctx.height.sample(c + d * length * 0.5)
		if absf(a - b) < best_range:
			best_range = absf(a - b)
			dir = d
	var normal := Vector2(-dir.y, dir.x)
	var kept: Array[Lot] = []
	var spare: Array[Lot] = []
	for t: float in SLOTS[kind]:
		for side: float in [-1.0, 1.0]:
			var lot := Lot.new()
			lot.center = c + dir * t + normal * side * (STREET_HALF + VERGE + lot.half.y)
			var front: Vector2 = -normal * side
			lot.yaw = atan2(front.x, front.y)
			if not _lot_ok(ctx, lot):
				continue
			lot.height = _lot_height(ctx, lot)
			if rng.randf() < 0.8:
				kept.append(lot)
			else:
				spare.append(lot)
	while kept.size() < MIN_LOTS[kind] and not spare.is_empty():
		kept.append(spare.pop_back())
	if kept.size() < MIN_LOTS[kind]:
		return null
	s.lots = kept
	var a0: Vector2 = c - dir * length * 0.5
	var a1: Vector2 = c + dir * length * 0.5
	s.streets.append(PackedVector2Array([a0, a1]))
	s.anchors.append(a0)
	s.anchors.append(a1)
	return s


func _lot_ok(ctx: GenContext, lot: Lot) -> bool:
	if not ctx.height.contains(lot.center, EDGE_KEEP_OUT - 10.0):
		return false
	for other: Settlement in ctx.settlements:
		for o: Lot in other.lots:
			if o.center.distance_to(lot.center) < 24.0:
				return false
	var lo: float = INF
	var hi: float = -INF
	for p: Vector2 in _lot_samples(lot):
		var h: float = ctx.height.sample(p)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return lo > ctx.water_level + DRY_MARGIN - 0.4 and hi - lo < 3.0


func _lot_height(ctx: GenContext, lot: Lot) -> float:
	var sum: float = 0.0
	var pts: Array[Vector2] = _lot_samples(lot)
	for p: Vector2 in pts:
		sum += ctx.height.sample(p)
	return maxf(sum / pts.size(), ctx.water_level + DRY_MARGIN)


func _lot_samples(lot: Lot) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			pts.append(lot.to_world(Vector2(x * lot.half.x, z * lot.half.y)))
	return pts


# ---------------------------------------------------------------------------
# Aplanissement et biomes
# ---------------------------------------------------------------------------

## Chaque lot est exactement plat ; autour, la hauteur rejoint le terrain sur FLATTEN_FALLOFF,
## en mélangeant les hauteurs des lots voisins (pondération inverse de la distance).
func _flatten_lots(ctx: GenContext) -> void:
	var g: MapGrid = ctx.height
	var n: int = g.res * g.res
	var acc_w := PackedFloat32Array()
	acc_w.resize(n)
	var acc_h := PackedFloat32Array()
	acc_h.resize(n)
	var infl := PackedFloat32Array()
	infl.resize(n)
	var exact := PackedFloat32Array()
	exact.resize(n)
	exact.fill(NAN)
	var touched := {}
	# Bord irrégulier : le replat déborde du rectangle par endroits (jamais en deçà) et le fondu
	# vers le terrain naturel s'allonge par endroits selon un bruit (pas d'arête droite).
	var edge := FastNoiseLite.new()
	edge.seed = ctx.seed_for("settlements/lot_edge")
	edge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	edge.frequency = 0.09
	var reach: float = FLATTEN_FALLOFF * (1.0 + FALLOFF_VARIATION) + EDGE_BULGE
	for lot: Lot in ctx.all_lots():
		var ir: Rect2i = g.index_rect(lot.bounds(reach))
		for j: int in range(ir.position.y, ir.end.y + 1):
			for i: int in range(ir.position.x, ir.end.x + 1):
				var k: int = j * g.res + i
				var p: Vector2 = g.world_of(i, j)
				var d: float = lot.distance_outside(p)
				if d > reach:
					continue
				if d <= 0.0:
					exact[k] = lot.height
				var bulge: float = (edge.get_noise_2d(p.x, p.y) * 0.5 + 0.5) * EDGE_BULGE
				var fall: float = FLATTEN_FALLOFF * (1.0 + FALLOFF_VARIATION * (edge.get_noise_2d(p.y + 517.0, p.x - 211.0) * 0.5 + 0.5))
				var de: float = maxf(d - bulge, 0.0)
				if de > fall:
					continue
				# Poids selon la vraie distance : le débord d'un lot ne tire pas le bord de son voisin.
				var w: float = 1.0 / (d * d + 0.01)
				acc_w[k] += w
				acc_h[k] += w * lot.height
				infl[k] = maxf(infl[k], 1.0 - smoothstep(0.0, fall, de))
				touched[k] = true
	var h: PackedFloat32Array = g.data
	for k: int in touched:
		if not is_nan(exact[k]):
			h[k] = exact[k]
		else:
			h[k] = lerpf(h[k], acc_h[k] / acc_w[k], infl[k])


## Zone bâtie autour des villages et hameaux, clairière autour des maisons isolées.
func _paint_biomes(ctx: GenContext) -> void:
	var b: BiomeMap = ctx.biomes
	var forest: PackedFloat32Array = b.layers[BiomeMap.Biome.FOREST].data
	var field: PackedFloat32Array = b.layers[BiomeMap.Biome.FIELD].data
	var marsh: PackedFloat32Array = b.layers[BiomeMap.Biome.MARSH].data
	var built: PackedFloat32Array = b.layers[BiomeMap.Biome.BUILT].data
	var g: MapGrid = ctx.height
	for s: Settlement in ctx.settlements:
		var reach: float = s.radius + 14.0
		var ir: Rect2i = g.index_rect(Rect2(s.center - Vector2(reach, reach), Vector2(reach, reach) * 2.0))
		for j: int in range(ir.position.y, ir.end.y + 1):
			for i: int in range(ir.position.x, ir.end.x + 1):
				var k: int = j * g.res + i
				var d: float = g.world_of(i, j).distance_to(s.center)
				var w: float = 1.0 - smoothstep(s.radius * 0.55, reach, d)
				if w <= 0.0:
					continue
				if s.kind == Settlement.Kind.ISOLATED:
					var clear: float = w * (1.0 - field[k] - marsh[k])
					field[k] += clear * 0.8
					forest[k] = maxf(forest[k] - clear * 0.8, 0.0)
				else:
					var add: float = maxf(w * (0.9 if s.kind == Settlement.Kind.VILLAGE else 0.6) - built[k], 0.0)
					var rest: float = forest[k] + field[k] + marsh[k]
					if rest > 0.0:
						var scale: float = maxf(rest - add, 0.0) / rest
						forest[k] *= scale
						field[k] *= scale
						marsh[k] *= scale
					built[k] += add
