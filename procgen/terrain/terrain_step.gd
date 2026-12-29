extends GenStep
## Sol du monde, une fois le relief définitif : maillage en chunks, mélange des matériaux
## (splat biomes + routes), collision, surfaces des pas, eau et bords de carte.
## Les trous de ctx.ground_holes (sous-sols des maisons) sont découpés exactement dans le
## maillage et dans la collision : une forme de hauteur par chunk, et pour un chunk troué une
## forme concave faite des triangles restants.

const CHUNK := 32 ## échantillons par côté de chunk
const ROAD_CELL := 0.5 ## résolution du splat des routes et de la grille des surfaces
## Couches du shader : [dossier/nom de texture, taille d'une tuile en mètres].
## Ordre imposé par terrain.gdshader : forêt, champ, marais, route de terre, gravier, pavé.
const LAYERS: Array[Array] = [
	["forest_leaves_02", 3.0],
	["withered_grass", 2.0],
	["mud_forest", 2.35],
	["muddy_tracks", 2.25],
	["gravel_road", 2.0],
	["road_damaged", 2.2],
]
const SHADER := preload("res://procgen/terrain/terrain.gdshader")
const WATER_MATERIAL := preload("res://env/water_material.tres")


func id() -> String:
	return "terrain"


func run(ctx: GenContext, out: Node3D) -> void:
	var road_res: int = int(round(ctx.map_size / ROAD_CELL)) + 1
	var road_img: PackedByteArray
	if ctx.memo.has("terrain/routes"):
		road_img = ctx.memo.fetch("terrain/routes")
	else:
		road_img = _road_splat(ctx, road_res)
		ctx.memo.put("terrain/routes", road_img)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"splat_biome", ImageTexture.create_from_image(_biome_splat(ctx)))
	mat.set_shader_parameter(&"splat_road", ImageTexture.create_from_image(
			Image.create_from_data(road_res, road_res, false, Image.FORMAT_RGBA8, road_img)))
	var o: Vector2 = ctx.height.origin
	mat.set_shader_parameter(&"map_rect", Vector4(o.x, o.y, ctx.map_size, ctx.map_size))
	mat.set_shader_parameter(&"water_level", ctx.water_level)
	for i: int in LAYERS.size():
		var tex_name: String = LAYERS[i][0]
		var dir: String = "res://assets/textures/%s/%s_" % [tex_name, tex_name]
		mat.set_shader_parameter("albedo_%d" % i, load(dir + "diff.jpg"))
		mat.set_shader_parameter("normal_%d" % i, load(dir + "nor_gl.jpg"))
		mat.set_shader_parameter("arm_%d" % i, load(dir + "arm.jpg"))
		mat.set_shader_parameter("tile_%d" % i, LAYERS[i][1])
	await ctx.checkpoint()
	_build_chunks(ctx, out, mat)
	await ctx.checkpoint()
	_build_body(ctx, out, road_img, road_res)
	_build_water(ctx, out)
	_build_bounds(ctx, out)


# ---------------------------------------------------------------------------
# Splats
# ---------------------------------------------------------------------------

func _biome_splat(ctx: GenContext) -> Image:
	var res: int = ctx.height.res
	var bytes := PackedByteArray()
	bytes.resize(res * res * 4)
	var forest: PackedFloat32Array = ctx.biomes.layers[BiomeMap.Biome.FOREST].data
	var field: PackedFloat32Array = ctx.biomes.layers[BiomeMap.Biome.FIELD].data
	var marsh: PackedFloat32Array = ctx.biomes.layers[BiomeMap.Biome.MARSH].data
	var built: PackedFloat32Array = ctx.biomes.layers[BiomeMap.Biome.BUILT].data
	for k: int in res * res:
		bytes[k * 4] = int(clampf(forest[k], 0.0, 1.0) * 255.0)
		bytes[k * 4 + 1] = int(clampf(field[k] + built[k], 0.0, 1.0) * 255.0)
		bytes[k * 4 + 2] = int(clampf(marsh[k], 0.0, 1.0) * 255.0)
		bytes[k * 4 + 3] = 255
	return Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, bytes)


## Couverture des routes par type (R terre, G gravier, B pavé) et cours des lots (A).
func _road_splat(ctx: GenContext, res: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(res * res * 4)
	var origin: Vector2 = ctx.height.origin
	for path: RoadNetwork.RoadPath in ctx.roads.paths:
		var hw: float = path.width * 0.5
		for s: int in path.points.size() - 1:
			var a: Vector2 = path.points[s]
			var b: Vector2 = path.points[s + 1]
			var ab: Vector2 = b - a
			var len2: float = maxf(ab.length_squared(), 1e-6)
			var ir: Rect2i = _cells(Rect2(a, Vector2.ZERO).expand(b).grow(hw + 1.0), origin, res)
			for j: int in range(ir.position.y, ir.end.y + 1):
				for i: int in range(ir.position.x, ir.end.x + 1):
					var q: Vector2 = origin + Vector2(i, j) * ROAD_CELL
					var t: float = clampf((q - a).dot(ab) / len2, 0.0, 1.0)
					var d: float = q.distance_to(a + ab * t)
					var cover: int = int((1.0 - smoothstep(hw - 0.7, hw + 0.5, d)) * 255.0)
					if cover <= 0:
						continue
					var kind: int = path.kinds[s] if t < 0.5 else path.kinds[s + 1]
					var k: int = (j * res + i) * 4
					for c: int in 3:
						if c == kind:
							bytes[k + c] = maxi(bytes[k + c], cover)
						else:
							# Une autre route plus couvrante a la priorité sur ce texel.
							bytes[k + c] = mini(bytes[k + c], 255 - cover)
	# Cours : contour arrondi (super-ellipse) rongé par un bruit, fondu sur 3 m : pas de rectangle net.
	var ragged := FastNoiseLite.new()
	ragged.seed = ctx.seed_for("terrain/yard")
	ragged.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ragged.frequency = 0.14
	ragged.fractal_octaves = 2
	for lot: Lot in ctx.all_lots():
		var ir: Rect2i = _cells(lot.bounds(2.5), origin, res)
		var r: float = minf(lot.half.x, lot.half.y)
		for j: int in range(ir.position.y, ir.end.y + 1):
			for i: int in range(ir.position.x, ir.end.x + 1):
				var q: Vector2 = origin + Vector2(i, j) * ROAD_CELL
				var l: Vector2 = lot.to_local(q)
				var u := Vector2(absf(l.x) / lot.half.x, absf(l.y) / lot.half.y)
				var s: float = pow(pow(u.x, 4.0) + pow(u.y, 4.0), 0.25)
				var edge: float = (1.0 - s) * r + 0.8 + ragged.get_noise_2d(q.x, q.y) * 2.4
				if edge > 0.0:
					var k: int = (j * res + i) * 4 + 3
					bytes[k] = maxi(bytes[k], int(smoothstep(0.0, 3.0, edge) * 255.0))
	return bytes


func _cells(r: Rect2, origin: Vector2, res: int) -> Rect2i:
	var a: Vector2 = (r.position - origin) / ROAD_CELL
	var b: Vector2 = (r.end - origin) / ROAD_CELL
	var i0: int = clampi(int(floor(a.x)), 0, res - 1)
	var j0: int = clampi(int(floor(a.y)), 0, res - 1)
	var i1: int = clampi(int(ceil(b.x)), 0, res - 1)
	var j1: int = clampi(int(ceil(b.y)), 0, res - 1)
	return Rect2i(i0, j0, i1 - i0, j1 - j0)


# ---------------------------------------------------------------------------
# Maillage
# ---------------------------------------------------------------------------

func _build_chunks(ctx: GenContext, out: Node3D, mat: Material) -> void:
	var g: MapGrid = ctx.height
	var h: PackedFloat32Array = g.data
	var res: int = g.res
	var side: int = CHUNK + 1
	var indices := PackedInt32Array()
	for j: int in CHUNK:
		for i: int in CHUNK:
			var a: int = j * side + i
			indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var count: int = (res - 1) / CHUNK
	for cz: int in count:
		for cx: int in count:
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			verts.resize(side * side)
			normals.resize(side * side)
			for j: int in side:
				var gj: int = cz * CHUNK + j
				var jm: int = maxi(gj - 1, 0) * res
				var jp: int = mini(gj + 1, res - 1) * res
				for i: int in side:
					var gi: int = cx * CHUNK + i
					var k: int = gj * res + gi
					var w: Vector2 = g.world_of(gi, gj)
					verts[j * side + i] = Vector3(w.x, h[k], w.y)
					var hx: float = h[gj * res + mini(gi + 1, res - 1)] - h[gj * res + maxi(gi - 1, 0)]
					var hz: float = h[jp + gi] - h[jm + gi]
					normals[j * side + i] = Vector3(-hx, 2.0 * g.cell, -hz).normalized()
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			if ctx.ground_holes.touches(_chunk_rect(g, cx, cz)):
				# Chunk troué : triangles recoupés, sans index ; normales interpolées.
				# Seuls les triangles proches d'un trou sont recoupés (normales recalculées).
				var holes: GroundHoles = ctx.ground_holes.subset(_chunk_rect(g, cx, cz))
				var cut := PackedVector3Array()
				var cut_normals := PackedVector3Array()
				for t: int in range(0, indices.size(), 3):
					var a: Vector3 = verts[indices[t]]
					var b: Vector3 = verts[indices[t + 1]]
					var c: Vector3 = verts[indices[t + 2]]
					if not holes.touches(Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z))):
						for k: int in 3:
							cut.append(verts[indices[t + k]])
							cut_normals.append(normals[indices[t + k]])
						continue
					var from: int = cut.size()
					holes.cut_triangle(a, b, c, cut)
					for v: int in range(from, cut.size()):
						cut_normals.append(_normal_at(g, cut[v]))
				arrays[Mesh.ARRAY_VERTEX] = cut
				arrays[Mesh.ARRAY_NORMAL] = cut_normals
			else:
				arrays[Mesh.ARRAY_VERTEX] = verts
				arrays[Mesh.ARRAY_NORMAL] = normals
				arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = mesh
			mi.material_override = mat
			out.add_child(mi)


func _build_body(ctx: GenContext, out: Node3D, road_img: PackedByteArray, road_res: int) -> void:
	var body := TerrainBody.new()
	body.name = "Body"
	body.set_meta(&"surface", &"mud")
	_build_collision(ctx, body)
	# Surface = type de la route qui couvre le plus le texel (s'il est couvert à plus de 50 %).
	body.surface_grid = _surface_grid(ctx, road_img, road_res)
	body.surface_res = road_res
	body.surface_cell = ROAD_CELL
	body.surface_origin = ctx.height.origin
	out.add_child(body)


func _surface_grid(ctx: GenContext, road_img: PackedByteArray, road_res: int) -> PackedByteArray:
	if ctx.memo.has("terrain/surfaces"):
		return ctx.memo.fetch("terrain/surfaces")
	var grid := PackedByteArray()
	grid.resize(road_res * road_res)
	for k: int in road_res * road_res:
		var best: int = 127
		for c: int in 3:
			if road_img[k * 4 + c] > best:
				best = road_img[k * 4 + c]
				grid[k] = c + 1
	ctx.memo.put("terrain/surfaces", grid)
	return grid


## Collision : une forme de hauteur par chunk (CHUNK + 1 échantillons de côté, bords partagés) ;
## un chunk qui touche un trou devient une forme concave de ses triangles recoupés.
func _build_collision(ctx: GenContext, body: StaticBody3D) -> void:
	var g: MapGrid = ctx.height
	var h: PackedFloat32Array = g.data
	var res: int = g.res
	var side: int = CHUNK + 1
	var count: int = (res - 1) / CHUNK
	for cz: int in count:
		for cx: int in count:
			var col := CollisionShape3D.new()
			col.name = "Chunk_%d_%d" % [cx, cz]
			if ctx.ground_holes.touches(_chunk_rect(g, cx, cz)):
				var holes: GroundHoles = ctx.ground_holes.subset(_chunk_rect(g, cx, cz))
				var faces := PackedVector3Array()
				for j: int in CHUNK:
					for i: int in CHUNK:
						var gi: int = cx * CHUNK + i
						var gj: int = cz * CHUNK + j
						var a: Vector3 = _vertex(g, gi, gj)
						var b: Vector3 = _vertex(g, gi + 1, gj)
						var c: Vector3 = _vertex(g, gi, gj + 1)
						var d: Vector3 = _vertex(g, gi + 1, gj + 1)
						holes.cut_triangle(a, b, c, faces)
						holes.cut_triangle(b, d, c, faces)
				var concave := ConcavePolygonShape3D.new()
				concave.set_faces(faces)
				col.shape = concave
			else:
				var data := PackedFloat32Array()
				data.resize(side * side)
				for j: int in side:
					for i: int in side:
						data[j * side + i] = h[(cz * CHUNK + j) * res + cx * CHUNK + i]
				var shape := HeightMapShape3D.new()
				shape.map_width = side
				shape.map_depth = side
				shape.map_data = data
				col.shape = shape
				col.scale = Vector3(ctx.cell, 1.0, ctx.cell)
				col.position = Vector3(g.origin.x + (cx * CHUNK + CHUNK * 0.5) * g.cell, 0.0, g.origin.y + (cz * CHUNK + CHUNK * 0.5) * g.cell)
			body.add_child(col)


func _vertex(g: MapGrid, i: int, j: int) -> Vector3:
	var w: Vector2 = g.world_of(i, j)
	return Vector3(w.x, g.data[j * g.res + i], w.y)


func _chunk_rect(g: MapGrid, cx: int, cz: int) -> Rect2:
	return Rect2(g.world_of(cx * CHUNK, cz * CHUNK), Vector2(CHUNK, CHUNK) * g.cell)


## Normale du relief en un point (différences centrées, comme le maillage).
func _normal_at(g: MapGrid, p: Vector3) -> Vector3:
	var e: float = g.cell
	var hx: float = g.sample(Vector2(p.x + e, p.z)) - g.sample(Vector2(p.x - e, p.z))
	var hz: float = g.sample(Vector2(p.x, p.z + e)) - g.sample(Vector2(p.x, p.z - e))
	return Vector3(-hx, 2.0 * e, -hz).normalized()


func _build_water(ctx: GenContext, out: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(ctx.map_size, ctx.map_size)
	plane.material = WATER_MATERIAL
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.position.y = ctx.water_level
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.add_child(water)


## Murs invisibles juste avant le bord de la carte.
func _build_bounds(ctx: GenContext, out: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Bounds"
	var half: float = ctx.map_size * 0.5 - 4.0
	for k: int in 4:
		var box := BoxShape3D.new()
		var along_x: bool = k < 2
		box.size = Vector3(ctx.map_size if along_x else 1.0, 60.0, 1.0 if along_x else ctx.map_size)
		var col := CollisionShape3D.new()
		col.shape = box
		var s: float = -1.0 if k % 2 == 0 else 1.0
		col.position = Vector3(0.0, 10.0, s * half) if along_x else Vector3(s * half, 10.0, 0.0)
		body.add_child(col)
	out.add_child(body)
