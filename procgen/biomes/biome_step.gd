extends GenStep
## Biomes : marais dans les creux proches de l'eau, clairières/champs là où un bruit
## d'ouverture est fort, forêt partout ailleurs. La zone bâtie est ajoutée par settlements.


func id() -> String:
	return "biomes"


func run(ctx: GenContext, _out: Node3D) -> void:
	var map := BiomeMap.new(ctx.map_size, ctx.cell)
	var open := FastNoiseLite.new()
	open.seed = ctx.seed_for("biomes/open")
	open.frequency = 0.011
	open.fractal_octaves = 2
	var wet := FastNoiseLite.new()
	wet.seed = ctx.seed_for("biomes/wet")
	wet.frequency = 0.03
	var forest: PackedFloat32Array = map.layers[BiomeMap.Biome.FOREST].data
	var field: PackedFloat32Array = map.layers[BiomeMap.Biome.FIELD].data
	var marsh: PackedFloat32Array = map.layers[BiomeMap.Biome.MARSH].data
	var h: PackedFloat32Array = ctx.height.data
	var res: int = ctx.height.res
	var wl: float = ctx.water_level
	for j: int in res:
		for i: int in res:
			var k: int = j * res + i
			var p: Vector2 = ctx.height.world_of(i, j)
			var m: float = smoothstep(wl + 1.3 + wet.get_noise_2d(p.x, p.y) * 0.6, wl + 0.25, h[k])
			var f: float = smoothstep(0.02, 0.28, open.get_noise_2d(p.x, p.y)) * (1.0 - m)
			marsh[k] = m
			field[k] = f
			forest[k] = maxf(1.0 - m - f, 0.0)
	ctx.biomes = map
