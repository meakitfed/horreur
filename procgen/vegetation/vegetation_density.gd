class_name VegetationDensity
extends RefCounted
## Carte de densité des espèces de végétation sur une grille de 4 m : biomes, bosquets et
## clairières (bruit), lisières (bords des routes et abords des lots). Les densités sont cumulées
## par couche (ordre du registre) : un tirage = une lecture de cellule et quelques comparaisons.

const CELL := 4.0
const GROVE_FREQ := 0.022 ## fréquence du bruit de bosquets (1/m)
const LOT_REACH := 10.0 ## portée de la lisière autour des lots (m)
const ROAD_RIM := Vector2(4.0, 9.0) ## lisière pleine puis nulle à ces distances du bord de route

var res: int = 0
var origin := Vector2.ZERO
var _stride: int = 0
var _cum := PackedFloat32Array() ## [cellule * espèces + espèce] : densité cumulée dans la couche
var _open := PackedFloat32Array() ## part de champ et de bâti (herbes plus sèches)
var _near := PackedByteArray() ## NEAR_ROAD | NEAR_LOT : vérifications exactes nécessaires

const NEAR_ROAD := 1
const NEAR_LOT := 2
## Marge des drapeaux : dégagement maximal d'une espèce + demi-diagonale de cellule (lots : marge
## rectangulaire de 2 m + dégagement, jusqu'à ~11 m en diagonale).
const NEAR_MARGIN := 3.0 + CELL * 0.75


func _init(ctx: GenContext, species: Array[VegetationSpecies.Species], lots: Array[Lot]) -> void:
	var grid := MapGrid.new(ctx.map_size, CELL)
	res = grid.res
	origin = grid.origin
	_stride = species.size()
	_near.resize(res * res)
	var rim: PackedFloat32Array = _rim(ctx, grid, lots)
	# Tableaux plats (boucle chaude : pas d'accès aux propriétés des espèces).
	var dens: Array[Vector4] = []
	var cluster := PackedFloat32Array()
	var edge := PackedFloat32Array()
	var ground := PackedByteArray()
	for sp: VegetationSpecies.Species in species:
		dens.append(Vector4(sp.density[0], sp.density[1], sp.density[2], sp.density[3]))
		cluster.append(sp.cluster)
		edge.append(sp.edge)
		ground.append(1 if sp.layer == VegetationSpecies.Layer.GROUND else 0)
	var grove := FastNoiseLite.new()
	grove.seed = ctx.seed_for("vegetation/grove")
	grove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	grove.frequency = GROVE_FREQ
	grove.fractal_octaves = 2
	var layers: Array[MapGrid] = ctx.biomes.layers
	var cum := PackedFloat32Array()
	cum.resize(res * res * _stride)
	_open.resize(res * res)
	var n: int = _stride
	for j: int in res:
		for i: int in res:
			var k: int = j * res + i
			var p: Vector2 = grid.world_of(i, j)
			var w4 := Vector4(layers[0].sample(p), layers[1].sample(p), layers[2].sample(p), layers[3].sample(p))
			var g: float = grove.get_noise_2d(p.x, p.y) * 1.8
			var r: float = rim[k]
			var acc_tall: float = 0.0
			var acc_ground: float = 0.0
			var base: int = k * n
			for s: int in n:
				var d: float = dens[s].dot(w4) * clampf(1.0 + cluster[s] * g, 0.0, 3.0) * (1.0 + edge[s] * r)
				if ground[s] == 1:
					acc_ground += d
					cum[base + s] = acc_ground
				else:
					acc_tall += d
					cum[base + s] = acc_tall
			_open[k] = w4.y + w4.w
	_cum = cum


## Cellule la plus proche d'un point (x, z).
func cell_of(p: Vector2) -> int:
	var i: int = clampi(int(roundf((p.x - origin.x) / CELL)), 0, res - 1)
	var j: int = clampi(int(roundf((p.y - origin.y) / CELL)), 0, res - 1)
	return j * res + i


## Espèce tirée parmi `cands` (une couche, ordre du registre) pour un tirage dans [0, 1), ou -1.
func pick(cell: int, cands: PackedInt32Array, roll: float) -> int:
	var base: int = cell * _stride
	for s: int in cands:
		if roll < _cum[base + s]:
			return s
	return -1


func openness(cell: int) -> float:
	return _open[cell]


## Drapeaux NEAR_ROAD / NEAR_LOT de la cellule : sans eux, ni route ni lot à portée.
func near(cell: int) -> int:
	return _near[cell]


## Lisière (0..1) : routes et lots tracés directement sur la grille (sans requête par cellule).
func _rim(ctx: GenContext, grid: MapGrid, lots: Array[Lot]) -> PackedFloat32Array:
	var road := PackedFloat32Array()
	road.resize(res * res)
	road.fill(INF)
	for path: RoadNetwork.RoadPath in ctx.roads.paths:
		var hw: float = path.width * 0.5
		for s: int in path.points.size() - 1:
			var a: Vector2 = path.points[s]
			var b: Vector2 = path.points[s + 1]
			var ab: Vector2 = b - a
			var len2: float = maxf(ab.length_squared(), 1e-6)
			var r: Rect2i = _cells(Rect2(a, Vector2.ZERO).expand(b).grow(hw + ROAD_RIM.y))
			for j: int in range(r.position.y, r.end.y + 1):
				for i: int in range(r.position.x, r.end.x + 1):
					var q: Vector2 = grid.world_of(i, j)
					var t: float = clampf((q - a).dot(ab) / len2, 0.0, 1.0)
					var k: int = j * res + i
					road[k] = minf(road[k], q.distance_to(a + ab * t) - hw)
	var lot_d := PackedFloat32Array()
	lot_d.resize(res * res)
	lot_d.fill(INF)
	for lot: Lot in lots:
		var r: Rect2i = _cells(lot.bounds(LOT_REACH))
		for j: int in range(r.position.y, r.end.y + 1):
			for i: int in range(r.position.x, r.end.x + 1):
				var k: int = j * res + i
				lot_d[k] = minf(lot_d[k], lot.distance_outside(grid.world_of(i, j)))
	var out := PackedFloat32Array()
	out.resize(res * res)
	for k: int in res * res:
		_near[k] = (NEAR_ROAD if road[k] < NEAR_MARGIN else 0) | (NEAR_LOT if lot_d[k] < 11.0 + CELL * 0.75 else 0)
		out[k] = maxf(1.0 - smoothstep(ROAD_RIM.x, ROAD_RIM.y, road[k]), 1.0 - smoothstep(3.0, LOT_REACH, lot_d[k]))
	return out


func _cells(r: Rect2) -> Rect2i:
	var a: Vector2 = (r.position - origin) / CELL
	var b: Vector2 = (r.end - origin) / CELL
	var i0: int = clampi(int(floor(a.x)), 0, res - 1)
	var j0: int = clampi(int(floor(a.y)), 0, res - 1)
	var i1: int = clampi(int(ceil(b.x)), 0, res - 1)
	var j1: int = clampi(int(ceil(b.y)), 0, res - 1)
	return Rect2i(i0, j0, i1 - i0, j1 - j0)
