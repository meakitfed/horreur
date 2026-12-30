class_name UndergroundField
extends RefCounted
## Vide des galeries d'un réseau en champ de distance signé (repère du réseau, y monde) :
## négatif dans l'air, positif dans la terre. Fonction pure du réseau (et de sa graine de bruit) :
## le maillage, les collisions (UndergroundSurface) et les points d'ancrage des zones en dérivent.
## Chaque case pose des primitives (UndergroundPrims) : bras (de son centre vers ses ouvertures, prolongés de EXT
## dans la case voisine), virage en arc, rond de croisement, bout arrondi des culs-de-sac,
## salle (rectangle arrondi, voûte en dôme, piliers, éboulis). Sur ce profil nominal, un bruit
## 3D n'agrandit que l'air (parois et voûtes irrégulières, jamais plus étroites que le profil) ;
## le sol reste plat au milieu (marche, navigation) et se relève en éboulis contre les parois.

## Pas de la grille d'échantillonnage (m) : divise le côté d'une case.
const V := 0.5
## Prolongement d'un bras dans la case voisine (m).
const EXT := 0.6
## Prolongement de l'air d'une tranchée au-delà de sa sortie (m).
const TRENCH_EXIT_EXT := 2.5
## Air d'une tranchée au-delà du trou du terrain (m) : la paroi reste sous la lèvre du terrain.
const TRENCH_MARGIN := 0.1
## Relief : parois, voûte (reste sous UndergroundLayout.CEIL_T), éboulis contre les parois.
const WALL_AMP := 0.42
const CEIL_AMP := 0.26
const RUBBLE := 0.28
const RUBBLE_BAND := 0.55
## Relief maximal des parois d'une salle : l'air reste dans ses cases (UndergroundRoomPlacer.INSET).
const MAX_ROOM_AMP := 0.55
## Hauteur au-dessus du sol sous laquelle les parois ne bougent pas (pied de paroi net).
const FOOT := 0.35
## Rond de croisement (facteur de la demi-largeur) et recul du fond d'un cul-de-sac (m).
const PAD_K := 1.12
const DEAD_END_REACH := 1.4
## Rayon des coins arrondis d'une salle et bande de retombée de sa voûte (m).
const ROOM_CORNER := 1.3
const ROOM_BAND := 2.0
## Fréquence du bruit des parois (1/m), étirement vertical (strates), bruit des éboulis.
const NOISE_FREQ := 0.32
const STRATA := 1.7
const RUBBLE_FREQ := 0.9
const FAR := 50.0

var net: UndergroundNetwork
var corridor: UndergroundModule
var half: float = 3.0
var _noise := FastNoiseLite.new()
var _rubble := FastNoiseLite.new()
var _prims: Dictionary[Vector2i, Array] = {}
var _near: Dictionary[Vector2i, Array] = {}
var _builder: UndergroundPrims
var _max_amp: float = WALL_AMP


func _init(p_net: UndergroundNetwork) -> void:
	net = p_net
	half = net.cell * 0.5
	corridor = UndergroundModules.by_id(&"couloir")
	_builder = UndergroundPrims.new(net, corridor)
	_noise.seed = net.noise_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = NOISE_FREQ
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3
	_rubble.seed = net.noise_seed + 7
	_rubble.frequency = RUBBLE_FREQ
	for r: UndergroundNetwork.Room in net.rooms:
		var t: UndergroundRoomType = UndergroundRoomTypes.by_id(r.type)
		if t != null:
			_max_amp = maxf(_max_amp, t.wall_amp)


## Cases dont le vide est maillé par le champ (les escaliers des caves ont leur propre géométrie).
static func meshed(c: UndergroundNetwork.Cell) -> bool:
	return c != null and c.role != UndergroundNetwork.Role.LINK


## Valeur du champ en p (repère du réseau).
func value(p: Vector3) -> float:
	var col: PackedFloat32Array = column(near(cell_of(Vector2(p.x, p.z))), p.x, p.z)
	return at_y(col, p.x, p.y, p.z)


## Valeurs du champ le long d'un rayon (p + d * t). Sur une verticale, la colonne est la même à
## chaque pas : calculée une seule fois.
func along(p: Vector3, d: Vector3) -> Callable:
	if d.x != 0.0 or d.z != 0.0:
		return func(t: float) -> float: return value(p + d * t)
	var col: PackedFloat32Array = column(near(cell_of(Vector2(p.x, p.z))), p.x, p.z)
	return func(t: float) -> float: return at_y(col, p.x, (p + d * t).y, p.z)


## Case (indices) contenant le point du plan.
func cell_of(q: Vector2) -> Vector2i:
	return Vector2i(roundi(q.x / net.cell), roundi(q.y / net.cell))


## Sol (y) en q (repère de la case c) : le plus bas des sols des primitives qui couvrent le point
## (tas d'éboulis et bourrelets contre les parois compris, voies d'accès d'une salle aplanies).
func floor_at(c: UndergroundNetwork.Cell, q: Vector2) -> float:
	var p: Vector2 = net.cell_center(c.at) + q
	var col: PackedFloat32Array = column(near(cell_of(p)), p.x, p.y)
	var y: float = INF
	for k: int in col.size() / 6:
		if col[k * 6] < 0.0:
			y = minf(y, col[k * 6 + 1])
	if is_inf(y):
		y = _floor(c, q)
		if c.room_id >= 0:
			y += _heap(net.rooms[c.room_id], p)
	return y


## Point de passage d'une case (repère de la case) : le centre (à côté de la voie ferrée s'il y
## en a une), ou le milieu de l'arc d'un virage.
func walk_point(c: UndergroundNetwork.Cell) -> Vector2:
	for pr: UndergroundPrims.Prim in prims(c.at):
		if pr.kind == UndergroundPrims.Kind.ARC:
			var corner: Vector2 = pr.a - net.cell_center(c.at)
			return corner - corner.normalized() * half
	if c.room_id >= 0:
		return _off_heaps(c)
	return beside_rails(c)


## Point d'une case de salle hors des tas d'éboulis et des piliers (le centre si possible).
func _off_heaps(c: UndergroundNetwork.Cell) -> Vector2:
	var r: UndergroundNetwork.Room = net.rooms[c.room_id]
	var center: Vector2 = net.cell_center(c.at)
	var best := Vector2.ZERO
	var best_h: float = INF
	for ring: float in [0.0, 0.8]:
		for k: int in (1 if ring == 0.0 else 8):
			var q: Vector2 = Vector2.RIGHT.rotated(k * TAU / 8.0) * ring
			var blocked: bool = false
			for pl: Vector2 in r.pillars:
				if pl.distance_to(center + q) < r.pillar_r + 0.9:
					blocked = true
			var h: float = _heap(r, center + q) + (10.0 if blocked else 0.0)
			if h < best_h - 0.01:
				best_h = h
				best = q
		if best_h < 0.02:
			break
	return best


## Décalage hors de la voie ferrée d'une case (et d'un wagonnet posé dessus), sinon zéro.
static func beside_rails(c: UndergroundNetwork.Cell) -> Vector2:
	var m: UndergroundModule = UndergroundModules.by_id(c.module)
	if m == null or not m.rails:
		return Vector2.ZERO
	var axis: int = c.rise_dir % 2 if c.is_slope() else (0 if c.mask == 5 else 1)
	var du := Vector2(UndergroundNetwork.DIRS[axis])
	return Vector2(-du.y, du.x) * (UndergroundDresser.RAIL_OFFSET + 0.2)


## Primitives qui peuvent toucher la case at (les siennes et celles de ses voisines).
func near(at: Vector2i) -> Array:
	if _near.has(at):
		return _near[at]
	var out: Array = []
	for k: int in 5:
		var b: Vector2i = at if k == 4 else at + UndergroundNetwork.DIRS[k]
		for pr: UndergroundPrims.Prim in prims(b):
			if not out.has(pr):
				out.append(pr)
	_near[at] = out
	return out


## Données d'une colonne (x, z) : 6 valeurs par primitive proche
## [distance au profil dans le plan, sol avec éboulis, plafond (y), sol nominal, plafond relatif, amplitude].
func column(ps: Array, x: float, z: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var p := Vector2(x, z)
	var reach: float = _max_amp + V * 2.0
	var rb: float = -1.0
	for pr: UndergroundPrims.Prim in ps:
		var d: float = 0.0
		var hw: float = pr.hw0
		var cr: float = pr.c0
		var band: float = hw
		match pr.kind:
			UndergroundPrims.Kind.SEG:
				var v: Vector2 = p - pr.a
				var s: float = v.dot(pr.u)
				var lat: float = absf(v.x * pr.u.y - v.y * pr.u.x)
				var k: float = clampf(s / pr.taper, 0.0, 1.0)
				hw = lerpf(pr.hw0, pr.hw1, k)
				cr = lerpf(pr.c0, pr.c1, k)
				band = hw
				d = maxf(lat - hw, maxf(pr.t0 - s, s - pr.t1))
			UndergroundPrims.Kind.PAD:
				d = p.distance_to(pr.a) - hw
			UndergroundPrims.Kind.ARC:
				var v2: Vector2 = p - pr.a
				d = maxf(absf(v2.length() - half) - hw, maxf(v2.dot(pr.u), v2.dot(pr.w)))
			UndergroundPrims.Kind.SHAFT:
				var qs: Vector2 = (p - pr.a).abs() - Vector2(hw, hw)
				d = Vector2(maxf(qs.x, 0.0), maxf(qs.y, 0.0)).length() + minf(maxf(qs.x, qs.y), 0.0)
			UndergroundPrims.Kind.ROOM:
				var ext: Vector2 = pr.rect.size * 0.5 - Vector2.ONE * ROOM_CORNER
				var q: Vector2 = (p - pr.rect.get_center()).abs() - ext
				d = Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - ROOM_CORNER
				band = ROOM_BAND
		if d > reach:
			continue
		var c: UndergroundNetwork.Cell = pr.cell
		var lq: Vector2 = (p - net.cell_center(c.at)).clamp(-Vector2.ONE * half, Vector2.ONE * half)
		var fl: float = _floor(c, lq)
		var fe: float = fl
		if pr.room != null:
			fe += _heap(pr.room, p)
		if pr.rubble > 0.0:
			if rb < 0.0:
				rb = clampf(0.5 + 0.7 * _rubble.get_noise_2d(x, z), 0.0, 1.0)
			fe += pr.rubble * rb * smoothstep(-RUBBLE_BAND, 0.1, d)
		var inner: float = clampf(-d / maxf(band, 0.01), 0.0, 1.0)
		var top: float = INF if pr.open_top else fl + cr - pr.arch * (1.0 - inner) * (1.0 - inner)
		out.push_back(d)
		out.push_back(fe)
		out.push_back(top)
		out.push_back(fl)
		out.push_back(cr)
		out.push_back(pr.amp)
	return out


## Valeur du champ à la hauteur y d'une colonne (x, z) (voir fill).
func at_y(col: PackedFloat32Array, x: float, y: float, z: float) -> float:
	var one := PackedFloat32Array([0.0])
	fill(col, x, z, y, 1, one, 0)
	return one[0]


## Valeurs du champ d'une colonne (x, z) pour count hauteurs depuis y0 (pas V), écrites dans out
## à partir de at. Loin de toute surface (roche sûre), la valeur est plafonnée à _far_rock() :
## seules les valeurs proches de la surface servent au maillage.
func fill(col: PackedFloat32Array, x: float, z: float, y0: float, count: int, out: PackedFloat32Array, at: int) -> void:
	var n_p: int = col.size() / 6
	var hi: float = _max_amp + V * 1.5
	var lo: float = -V * 1.5
	var dmin: float = INF
	var ymin: float = INF
	var ymax: float = -INF
	for k: int in n_p:
		var o: int = k * 6
		dmin = minf(dmin, col[o])
		ymin = minf(ymin, col[o + 1])
		ymax = maxf(ymax, col[o + 2])
	if n_p == 0 or dmin > hi:
		for j: int in count:
			out[at + j] = hi
		return
	var pil: PackedVector3Array = _column_pillars(x, z)
	for j: int in count:
		var y: float = y0 + j * V
		if y < ymin - hi or y > ymax + hi:
			out[at + j] = hi
			continue
		var base: float = INF
		for k: int in n_p:
			var o: int = k * 6
			base = minf(base, maxf(col[o], maxf(col[o + 1] - y, y - col[o + 2])))
		var n: float = -1.0
		var f_out: float = base
		if base > lo and base < hi:
			n = _n3(x, y, z)
			f_out = INF
			for k: int in n_p:
				var o: int = k * 6
				var f: float = maxf(col[o], maxf(col[o + 1] - y, y - col[o + 2]))
				var h: float = y - col[o + 3]
				var foot: float = smoothstep(0.0, FOOT, h)
				var a: float = col[o + 5] * foot
				if col[o + 4] > 0.0:
					a = lerpf(a, CEIL_AMP * foot, smoothstep(0.55, 0.92, h / col[o + 4]))
				f_out = minf(f_out, f - a * n)
		for q: Vector3 in pil:
			var g: float = q.z - Vector2(q.x, q.y).distance_to(Vector2(x, z))
			if n < 0.0 and g > -0.8 and g < 0.8:
				n = _n3(x, y, z)
			f_out = maxf(f_out, g - 0.35 * (maxf(n, 0.0) - 0.5))
		out[at + j] = minf(f_out, hi)


## Piliers proches de la colonne (x, z, rayon).
func _column_pillars(x: float, z: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	if net.rooms.is_empty():
		return out
	var c: UndergroundNetwork.Cell = net.get_cell(cell_of(Vector2(x, z)))
	if c == null or c.room_id < 0:
		return out
	var r: UndergroundNetwork.Room = net.rooms[c.room_id]
	for q: Vector2 in r.pillars:
		if q.distance_to(Vector2(x, z)) < r.pillar_r + 1.5:
			out.append(Vector3(q.x, q.y, r.pillar_r))
	return out


func _n3(x: float, y: float, z: float) -> float:
	return clampf(0.5 + 0.75 * _noise.get_noise_3d(x, y * STRATA, z), 0.0, 1.0)


func _floor(c: UndergroundNetwork.Cell, q: Vector2) -> float:
	var y: float = net.level_y(c.level)
	if c.rise_dir < 0:
		return y
	var t: float = q.dot(Vector2(UndergroundNetwork.DIRS[c.rise_dir])) / net.cell + 0.5
	return y + c.rise * t


## Hauteur des tas d'éboulis d'une salle en p.
func _heap(r: UndergroundNetwork.Room, p: Vector2) -> float:
	var h: float = 0.0
	for e: Vector3 in r.heaps:
		var t: float = Vector2(e.x, e.y).distance_to(p) / r.heap_r
		if t < 1.0:
			h = maxf(h, e.z * (1.0 - t * t) * (1.0 - t * t))
	return h


## Primitives d'air d'une case (vide pour les escaliers des caves et hors réseau).
func prims(at: Vector2i) -> Array:
	if _prims.has(at):
		return _prims[at]
	var out: Array = []
	var c: UndergroundNetwork.Cell = net.get_cell(at)
	if meshed(c):
		_builder.build(c, out)
	_prims[at] = out
	return out
