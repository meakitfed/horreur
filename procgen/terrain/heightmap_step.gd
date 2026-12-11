extends GenStep
## Relief : grandes collines douces, cuvettes basses (futurs marais), petites bosses,
## remontée des bords pour fermer la carte. Fixe aussi le niveau de l'eau.

const HILLS_HEIGHT := 9.0
const BASIN_DEPTH := 3.5
const EDGE_WIDTH := 36.0
const EDGE_HEIGHT := 14.0
## Part de la carte (intérieur) sous le niveau de l'eau, avant aplanissements.
const WATER_PERCENTILE := 0.10


func id() -> String:
	return "heightmap"


func run(ctx: GenContext, _out: Node3D) -> void:
	var grid := MapGrid.new(ctx.map_size, ctx.cell)
	var hills: FastNoiseLite = _noise(ctx, "hills", 0.0045, 4)
	var mid: FastNoiseLite = _noise(ctx, "mid", 0.022, 3)
	var bumps: FastNoiseLite = _noise(ctx, "bumps", 0.09, 2)
	var basins: FastNoiseLite = _noise(ctx, "basins", 0.009, 2)
	var half: float = ctx.map_size * 0.5
	for j: int in grid.res:
		for i: int in grid.res:
			var p: Vector2 = grid.world_of(i, j)
			var h: float = hills.get_noise_2d(p.x, p.y) * HILLS_HEIGHT
			h += mid.get_noise_2d(p.x, p.y) * 1.6 + bumps.get_noise_2d(p.x, p.y) * 0.3
			h -= smoothstep(0.05, 0.45, basins.get_noise_2d(p.x, p.y)) * BASIN_DEPTH
			var edge: float = maxf(absf(p.x), absf(p.y))
			h += smoothstep(half - EDGE_WIDTH, half - 2.0, edge) * (EDGE_HEIGHT + mid.get_noise_2d(p.y, p.x) * 3.0)
			grid.data[j * grid.res + i] = h
	ctx.height = grid
	ctx.water_level = _percentile(grid, half - EDGE_WIDTH, WATER_PERCENTILE)


func _noise(ctx: GenContext, key: String, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = ctx.seed_for("heightmap/" + key)
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


func _percentile(grid: MapGrid, inner: float, q: float) -> float:
	var values: Array[float] = []
	for j: int in range(0, grid.res, 4):
		for i: int in range(0, grid.res, 4):
			var p: Vector2 = grid.world_of(i, j)
			if absf(p.x) < inner and absf(p.y) < inner:
				values.append(grid.data[j * grid.res + i])
	values.sort()
	return values[int(values.size() * q)]
