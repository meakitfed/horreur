extends GenStep
## Navmesh de la créature : un NavigationRegion3D cuit par tuile de TILE m, seulement là où
## il y a quelque chose à parcourir : autour des établissements (maisons comprises) et le long
## des routes. Source de la cuisson : le relief tiré de ctx.height (cellules retenues, hors de
## l'eau, percé par ctx.ground_holes et sous les îlots) et les collisions (couche 1) des nœuds de
## ctx.nav_geometry (végétation). Chaque îlot de ctx.nav_islands (une maison, avec ses niveaux
## et ses escaliers) a sa propre région, cuite dans son repère, et des liens vers le terrain.
## Les tuiles sont cuites hors du thread principal quand la génération est étalée (ctx.tree).

const TILE := 32.0
const BORDER := 1.0
const CELL_SIZE := 0.125
const CELL_HEIGHT := 0.1
## 2 cellules : une porte intérieure de 0,85 m garde ~0,35 m de passage. Égal au rayon de la
## capsule de la créature. (0,3 m arrondirait à 3 cellules, 0,375 m : des portes se fermeraient.)
const AGENT_RADIUS := 0.25
const AGENT_HEIGHT := 1.8
## Marche franchissable : la capsule de la créature ne monte pas sur un meuble bas (~0,4 m)
## que Recast, arrondi à la cellule, laisserait passer avec 0,3 m.
const AGENT_CLIMB := 0.2
## Pente franchissable, un peu sous floor_max_angle (50°) du joueur et de la créature : à 40°, le
## talus d'un lot aplani en contrebas de la route (triangles du relief à ~45°) coupait toute une
## maison du reste du monde alors que le joueur le descend.
const AGENT_SLOPE := 47.0
## Partitions essayées pour un îlot, dans l'ordre.
const PARTITIONS: Array[NavigationMesh.SamplePartitionType] = [NavigationMesh.SAMPLE_PARTITION_MONOTONE,
		NavigationMesh.SAMPLE_PARTITION_WATERSHED, NavigationMesh.SAMPLE_PARTITION_LAYERS]
## Bande couverte de part et d'autre de la chaussée, et marge autour d'un établissement.
const ROAD_MARGIN := 12.0
const SETTLEMENT_MARGIN := 20.0


func id() -> String:
	return "navigation"


## Réglages communs à toutes les tuiles (et au test des portes).
static func new_navmesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = CELL_SIZE
	nm.cell_height = CELL_HEIGHT
	nm.agent_radius = AGENT_RADIUS
	nm.agent_height = AGENT_HEIGHT
	nm.agent_max_climb = AGENT_CLIMB
	nm.agent_max_slope = AGENT_SLOPE
	# Partition monotone : autour des cages d'escalier superposées, la partition par défaut
	# (watershed) perd des régions entières (triangulation de contours ratée) et la partition en
	# couches crée des jonctions en T que la carte de navigation ne relie pas.
	nm.sample_partition_type = NavigationMesh.SAMPLE_PARTITION_MONOTONE
	return nm


## La carte de navigation doit avoir la même grille que les navmesh pour souder les tuiles.
## Dans une région, la carte relie deux polygones quand les sommets de leur arête tombent dans
## les mêmes cases de (cellule × MERGE_SCALE), arrondies par floor. À l'échelle 1 (défaut), deux
## sommets voisins d'une cellule tombent souvent dans la même case : sommets alignés sur la grille
## à un epsilon près, ou maison tournée (îlot placé par place_mesh). L'arête est alors revendiquée
## par plus de deux polygones, la carte en ignore une (« edge error(s) ») et coupe par exemple un
## palier d'escalier du couloir. Avec des cases de ~1 cm (0,1 : minimum accepté par le serveur),
## seuls les sommets réellement communs (même indice dans le navmesh) se soudent, comme le
## suppose island_score. Entre régions (tuiles, îlots), la soudure passe par la marge de
## connexion des arêtes, que ce réglage ne touche pas.
const MERGE_SCALE := 0.1


static func setup_map(map: RID) -> void:
	NavigationServer3D.map_set_cell_size(map, CELL_SIZE)
	NavigationServer3D.map_set_cell_height(map, CELL_HEIGHT)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, MERGE_SCALE)


func run(ctx: GenContext, out: Node3D) -> void:
	setup_map(out.get_world_3d().navigation_map)
	var template: NavigationMesh = new_navmesh()
	# Collisions découpées par enfant (une maison, un corps de végétation...) : chaque tuile ne
	# reçoit que les morceaux qui la touchent, la cuisson ne traite pas toute la carte.
	var pieces: Array[NavigationMeshSourceGeometryData3D] = []
	var boxes: Array[AABB] = []
	for root: Node3D in ctx.nav_geometry:
		for child: Node in root.get_children():
			var piece := NavigationMeshSourceGeometryData3D.new()
			NavigationServer3D.parse_source_geometry_data(template, piece, child)
			# Le parseur rend la géométrie dans le repère du nœud passé : on la remet dans
			# celui du monde (une maison est placée et tournée sur son lot).
			if piece.has_data() and child is Node3D and not (child as Node3D).global_transform.is_equal_approx(Transform3D.IDENTITY):
				piece = _to_world(piece, (child as Node3D).global_transform)
			if piece.has_data():
				pieces.append(piece)
				boxes.append(piece.get_bounds())
	# Terrain percé sous les sous-sols et sous l'emprise des îlots (cuits à part plus bas).
	var holes := GroundHoles.new()
	for q: PackedVector2Array in ctx.ground_holes.quads:
		holes.add_quad(q)
	for island: NavIsland in ctx.nav_islands:
		for q: PackedVector2Array in island.holes:
			holes.add_quad(q)
	await ctx.checkpoint()
	var mask: PackedByteArray = _coverage(ctx)
	await ctx.checkpoint()

	var g: MapGrid = ctx.height
	var y_lo: float = minf(ctx.water_level, _min(g.data)) - 2.0
	# Jusqu'au plancher du second étage d'une maison posée au plus haut, plus l'agent.
	var y_hi: float = _max(g.data) + 12.0
	var count: int = int(ceil(ctx.map_size / TILE))
	var regions: Array[NavigationRegion3D] = []
	var meshes: Array[NavigationMesh] = []
	for tz: int in count:
		for tx: int in count:
			# La bordure (rognée après cuisson) déborde sur les voisines : les bords des tuiles
			# tombent pile sur la grille et se soudent.
			var area := Rect2(g.origin + Vector2(tx, tz) * TILE, Vector2(TILE, TILE)).grow(BORDER)
			var source := NavigationMeshSourceGeometryData3D.new()
			if not _add_terrain(g, mask, area, source, holes):
				continue
			var bounds := AABB(Vector3(area.position.x, y_lo, area.position.y), Vector3(area.size.x, y_hi - y_lo, area.size.y))
			for k: int in pieces.size():
				if boxes[k].intersects(bounds):
					source.merge(pieces[k])
			var nm: NavigationMesh = template.duplicate()
			nm.border_size = BORDER
			nm.filter_baking_aabb = bounds
			if ctx.tree != null:
				NavigationServer3D.bake_from_source_geometry_data_async(nm, source)
			else:
				NavigationServer3D.bake_from_source_geometry_data(nm, source)
			var region := NavigationRegion3D.new()
			region.name = "Tile_%d_%d" % [tx, tz]
			regions.append(region)
			meshes.append(nm)
	# Îlots : géométrie lue dans le repère du nœud, région placée par sa transformation.
	var island_meshes: Array[NavigationMesh] = await _bake_islands(ctx, template)
	for k: int in ctx.nav_islands.size():
		var island: NavIsland = ctx.nav_islands[k]
		var region := NavigationRegion3D.new()
		region.name = "Island_%s" % island.root.name
		regions.append(region)
		meshes.append(place_mesh(island_meshes[k], island.root.global_transform))
		for pair: PackedVector3Array in island.links:
			var link := NavigationLink3D.new()
			link.start_position = pair[0]
			link.end_position = pair[1]
			out.add_child(link)
	# Cuisson en tâche de fond : on rend la main jusqu'à ce que toutes les tuiles soient prêtes.
	while ctx.tree != null and _baking(meshes):
		await ctx.checkpoint()
	for k: int in regions.size():
		# Tuile sans polygone (sol retenu trop petit) : rien à garder.
		if meshes[k].get_polygon_count() == 0:
			regions[k].free()
			continue
		regions[k].navigation_mesh = meshes[k]
		out.add_child(regions[k])


## Recast laisse de rares jonctions en T (un sommet posé au milieu de l'arête d'un voisin) ; la
## carte de navigation ne relie que des arêtes identiques : on insère ces sommets dans les arêtes
## libres. Sans cela, une cage d'escalier ou une pièce peut se retrouver coupée du reste.
static func weld_t_junctions(nm: NavigationMesh) -> void:
	var verts: PackedVector3Array = nm.get_vertices()
	var polys: Array[PackedInt32Array] = []
	var uses: Dictionary = {}
	for pi: int in nm.get_polygon_count():
		var poly: PackedInt32Array = nm.get_polygon(pi)
		polys.append(poly)
		for k: int in poly.size():
			var e := Vector2i(mini(poly[k], poly[(k + 1) % poly.size()]), maxi(poly[k], poly[(k + 1) % poly.size()]))
			uses[e] = int(uses.get(e, 0)) + 1
	# Sommets rangés par case de 1 m (plan x, z).
	var grid: Dictionary = {}
	for v: int in verts.size():
		var c := Vector2i(floori(verts[v].x), floori(verts[v].z))
		(grid.get_or_add(c, []) as Array).append(v)
	var fixed: PackedVector3Array = _fix_contour_heights(verts, polys, uses, grid)
	var changed: bool = not fixed.is_empty()
	if changed:
		verts = fixed
		nm.set_vertices(verts)
	for pi: int in polys.size():
		var poly: PackedInt32Array = polys[pi]
		var out := PackedInt32Array()
		for k: int in poly.size():
			var ia: int = poly[k]
			var ib: int = poly[(k + 1) % poly.size()]
			out.append(ia)
			if int(uses[Vector2i(mini(ia, ib), maxi(ia, ib))]) != 1:
				continue
			var a: Vector3 = verts[ia]
			var b: Vector3 = verts[ib]
			var ab: Vector3 = b - a
			var len2: float = ab.length_squared()
			if len2 < 1e-6:
				continue
			var found: Array[Vector2] = [] ## (t, sommet)
			for cx: int in range(floori(minf(a.x, b.x)), floori(maxf(a.x, b.x)) + 1):
				for cz: int in range(floori(minf(a.z, b.z)), floori(maxf(a.z, b.z)) + 1):
					for v: int in grid.get(Vector2i(cx, cz), []):
						if v == ia or v == ib:
							continue
						var t: float = (verts[v] - a).dot(ab) / len2
						if t > 0.01 and t < 0.99 and (a + ab * t).distance_to(verts[v]) < 0.02:
							found.append(Vector2(t, v))
			found.sort()
			for f: Vector2 in found:
				out.append(int(f.y))
				changed = true
		polys[pi] = out
	if not changed:
		return
	nm.clear_polygons()
	for poly: PackedInt32Array in polys:
		nm.add_polygon(poly)


## Au bord d'une trémie (cage d'escalier au-dessus d'une volée ou d'un palier), Recast prend
## parfois la hauteur d'un sommet de contour sur le niveau du dessous : l'arête libre a-b d'un
## polygone devient a-v-b chez son voisin, v au même endroit en (x, z) mais 2 ou 3 m plus bas.
## Les deux polygones ne partagent plus d'arête et un niveau entier peut être coupé du reste.
## On remet v à la hauteur de a-b quand : a-v et v-b sont libres, v est sur le segment a-b en
## (x, z), et tous les polygones de v contiennent a ou b (v n'appartient qu'à ce bord).
## La soudure des jonctions en T insère ensuite v dans a-b. Rend les sommets corrigés, ou un
## tableau vide si rien n'a changé (un PackedVector3Array est passé par copie).
static func _fix_contour_heights(source: PackedVector3Array, polys: Array[PackedInt32Array], uses: Dictionary, grid: Dictionary) -> PackedVector3Array:
	var verts: PackedVector3Array = source.duplicate()
	var of_vertex: Dictionary = {} ## sommet -> indices des polygones qui l'utilisent
	for pi: int in polys.size():
		for v: int in polys[pi]:
			(of_vertex.get_or_add(v, []) as Array).append(pi)
	var changed: bool = false
	for e: Vector2i in uses:
		if int(uses[e]) != 1:
			continue
		var a: Vector3 = verts[e.x]
		var b: Vector3 = verts[e.y]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var len2: float = ab.length_squared()
		if len2 < 1e-6:
			continue
		for cx: int in range(floori(minf(a.x, b.x)), floori(maxf(a.x, b.x)) + 1):
			for cz: int in range(floori(minf(a.z, b.z)), floori(maxf(a.z, b.z)) + 1):
				for v: int in grid.get(Vector2i(cx, cz), []):
					if v == e.x or v == e.y:
						continue
					var w := Vector2(verts[v].x - a.x, verts[v].z - a.z)
					var t: float = w.dot(ab) / len2
					if t <= 0.01 or t >= 0.99 or (w - ab * t).length() > 0.02:
						continue
					var y: float = lerpf(a.y, b.y, t)
					if absf(verts[v].y - y) < 0.02:
						continue
					if int(uses.get(Vector2i(mini(e.x, v), maxi(e.x, v)), 0)) != 1 \
							or int(uses.get(Vector2i(mini(v, e.y), maxi(v, e.y)), 0)) != 1:
						continue
					var only_here: bool = true
					for pi: int in of_vertex.get(v, []):
						if not polys[pi].has(e.x) and not polys[pi].has(e.y):
							only_here = false
					if only_here:
						verts[v].y = y
						changed = true
	return verts if changed else PackedVector3Array()


func _to_world(piece: NavigationMeshSourceGeometryData3D, xform: Transform3D) -> NavigationMeshSourceGeometryData3D:
	var verts: PackedFloat32Array = piece.get_vertices()
	var idx: PackedInt32Array = piece.get_indices()
	# add_faces attend l'ordre des faces de Godot et le retourne : on lui rend cet ordre.
	var faces := PackedVector3Array()
	faces.resize(idx.size())
	for k: int in idx.size():
		var v: int = idx[k - k % 3 + (0 if k % 3 == 0 else 3 - k % 3)] * 3
		faces[k] = Vector3(verts[v], verts[v + 1], verts[v + 2])
	var out := NavigationMeshSourceGeometryData3D.new()
	out.add_faces(faces, xform)
	return out


## Navmesh de chaque îlot : partition monotone d'abord ; si des lieux de l'îlot restent coupés de
## son entrée, on recuit avec les autres partitions et on garde la meilleure.
func _bake_islands(ctx: GenContext, template: NavigationMesh) -> Array[NavigationMesh]:
	var sources: Array[NavigationMeshSourceGeometryData3D] = []
	for island: NavIsland in ctx.nav_islands:
		var source := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(template, source, island.root)
		sources.append(source)
		await ctx.checkpoint()
	var best: Array[NavigationMesh] = []
	var scores: Array[int] = []
	best.resize(sources.size())
	scores.resize(sources.size())
	scores.fill(-1)
	var pending: Array[int] = []
	pending.assign(range(sources.size()))
	for part: NavigationMesh.SamplePartitionType in PARTITIONS:
		var round: Array[NavigationMesh] = []
		for i: int in pending:
			var nm: NavigationMesh = template.duplicate()
			nm.sample_partition_type = part
			if ctx.tree != null:
				NavigationServer3D.bake_from_source_geometry_data_async(nm, sources[i])
			else:
				NavigationServer3D.bake_from_source_geometry_data(nm, sources[i])
			round.append(nm)
		while ctx.tree != null and _baking(round):
			await ctx.checkpoint()
		var still: Array[int] = []
		for k: int in pending.size():
			var i: int = pending[k]
			weld_t_junctions(round[k])
			var score: int = island_score(round[k], ctx.nav_islands[i])
			if score > scores[i]:
				scores[i] = score
				best[i] = round[k]
			if scores[i] < ctx.nav_islands[i].probes.size():
				still.append(i)
		pending = still
		await ctx.checkpoint()
		if pending.is_empty():
			break
	return best


## Sommets d'un navmesh cuit dans un repère local remis dans le repère du monde : la région reste
## à l'identité (une région tournée perd des polygones dans les requêtes de la carte, près de
## ses bords).
static func place_mesh(nm: NavigationMesh, xform: Transform3D) -> NavigationMesh:
	var verts: PackedVector3Array = nm.get_vertices()
	for k: int in verts.size():
		verts[k] = xform * verts[k]
	nm.set_vertices(verts)
	return nm


## Version d'un seul tenant (tests, maison seule) : même choix de partition que la génération.
static func bake_island(island: NavIsland) -> NavigationMesh:
	var template: NavigationMesh = new_navmesh()
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(template, source, island.root)
	var best: NavigationMesh = null
	var best_score: int = -1
	for part: NavigationMesh.SamplePartitionType in PARTITIONS:
		var nm: NavigationMesh = template.duplicate()
		nm.sample_partition_type = part
		NavigationServer3D.bake_from_source_geometry_data(nm, source)
		weld_t_junctions(nm)
		var score: int = island_score(nm, island)
		if score > best_score:
			best_score = score
			best = nm
		if score >= island.probes.size():
			break
	return best


## Nombre de lieux de l'îlot (ctx.probes) reliés au départ de son premier lien, sur un navmesh
## cuit dans le repère de island.root (polygones reliés par arêtes communes, comme la carte).
static func island_score(nm: NavigationMesh, island: NavIsland) -> int:
	var verts: PackedVector3Array = nm.get_vertices()
	var count: int = nm.get_polygon_count()
	if count == 0:
		return 0
	var parent := PackedInt32Array()
	parent.resize(count)
	for pi: int in count:
		parent[pi] = pi
	var edges: Dictionary = {}
	var cells: Dictionary = {} ## case de 1 m -> polygones qui la touchent
	for pi: int in count:
		var poly: PackedInt32Array = nm.get_polygon(pi)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for k: int in poly.size():
			var a: int = poly[k]
			var b: int = poly[(k + 1) % poly.size()]
			var e := Vector2i(mini(a, b), maxi(a, b))
			# Comme la carte : une arête ne relie que les deux premiers polygones qui la portent
			# (au-delà, « edge error » et polygone non relié par cette arête).
			if not edges.has(e):
				edges[e] = pi
			elif int(edges[e]) >= 0:
				_union(parent, pi, edges[e])
				edges[e] = -1
			lo = lo.min(Vector2(verts[a].x, verts[a].z))
			hi = hi.max(Vector2(verts[a].x, verts[a].z))
		for cx: int in range(floori(lo.x), floori(hi.x) + 1):
			for cz: int in range(floori(lo.y), floori(hi.y) + 1):
				(cells.get_or_add(Vector2i(cx, cz), []) as Array).append(pi)
	var inv: Transform3D = island.root.global_transform.affine_inverse()
	if island.links.is_empty():
		return 0
	var start: int = _poly_at(nm, verts, cells, inv * island.links[0][0])
	if start < 0:
		return 0
	var root: int = _find(parent, start)
	var score: int = 0
	for pts: PackedVector3Array in island.probes:
		for p: Vector3 in pts:
			var pi: int = _poly_at(nm, verts, cells, inv * p)
			if pi >= 0 and _find(parent, pi) == root:
				score += 1
				break
	return score


static func _poly_at(nm: NavigationMesh, verts: PackedVector3Array, cells: Dictionary, p: Vector3) -> int:
	for pi: int in cells.get(Vector2i(floori(p.x), floori(p.z)), []):
		var poly: PackedInt32Array = nm.get_polygon(pi)
		var inside: bool = true
		var sign: float = 0.0
		var y: float = 0.0
		for k: int in poly.size():
			var a: Vector3 = verts[poly[k]]
			var b: Vector3 = verts[poly[(k + 1) % poly.size()]]
			y += a.y
			var c: float = (b.x - a.x) * (p.z - a.z) - (b.z - a.z) * (p.x - a.x)
			if absf(c) < 1e-6:
				continue
			if sign == 0.0:
				sign = signf(c)
			elif signf(c) != sign:
				inside = false
				break
		if inside and absf(y / poly.size() - p.y) < 0.6:
			return pi
	return -1


static func _find(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


static func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	parent[_find(parent, a)] = _find(parent, b)


func _baking(list: Array[NavigationMesh]) -> bool:
	for nm: NavigationMesh in list:
		if NavigationServer3D.is_baking_navigation_mesh(nm):
			return true
	return false


## 1 pour chaque cellule de la grille de hauteur (coin (i, j)) à couvrir : bande autour des
## routes, disque autour des établissements, hors de l'eau.
func _coverage(ctx: GenContext) -> PackedByteArray:
	var g: MapGrid = ctx.height
	var res: int = g.res
	var mask := PackedByteArray()
	mask.resize(res * res)
	for path: RoadNetwork.RoadPath in ctx.roads.paths:
		var reach: float = path.width * 0.5 + ROAD_MARGIN
		for s: int in path.points.size() - 1:
			var a: Vector2 = path.points[s]
			var b: Vector2 = path.points[s + 1]
			var ab: Vector2 = b - a
			var len2: float = maxf(ab.length_squared(), 1e-6)
			var ir: Rect2i = g.index_rect(Rect2(a, Vector2.ZERO).expand(b).grow(reach))
			for j: int in range(ir.position.y, ir.end.y):
				for i: int in range(ir.position.x, ir.end.x):
					var q: Vector2 = g.world_of(i, j) + Vector2(0.5, 0.5) * g.cell
					var t: float = clampf((q - a).dot(ab) / len2, 0.0, 1.0)
					if q.distance_to(a + ab * t) <= reach:
						mask[j * res + i] = 1
	for st: Settlement in ctx.settlements:
		var reach: float = st.radius + SETTLEMENT_MARGIN
		var ir: Rect2i = g.index_rect(Rect2(st.center, Vector2.ZERO).grow(reach))
		for j: int in range(ir.position.y, ir.end.y):
			for i: int in range(ir.position.x, ir.end.x):
				if (g.world_of(i, j) + Vector2(0.5, 0.5) * g.cell).distance_to(st.center) <= reach:
					mask[j * res + i] = 1
	# Cellule entièrement sous l'eau : pas de navigation.
	var h: PackedFloat32Array = g.data
	var w: float = ctx.water_level
	for j: int in res - 1:
		for i: int in res - 1:
			var k: int = j * res + i
			if mask[k] == 1 and h[k] < w and h[k + 1] < w and h[k + res] < w and h[k + res + 1] < w:
				mask[k] = 0
	return mask


## Sol de la zone : deux triangles par cellule retenue (sens attendu par Recast pour un sol
## praticable), recoupés là où une cellule touche un trou. Faux si aucune cellule n'est retenue.
func _add_terrain(g: MapGrid, mask: PackedByteArray, area: Rect2, source: NavigationMeshSourceGeometryData3D, all_holes: GroundHoles) -> bool:
	var holes: GroundHoles = all_holes.subset(area)
	var ir: Rect2i = g.index_rect(area)
	var w: int = ir.size.x + 1
	var verts := PackedFloat32Array()
	verts.resize(w * (ir.size.y + 1) * 3)
	var n: int = 0
	for j: int in range(ir.position.y, ir.end.y + 1):
		for i: int in range(ir.position.x, ir.end.x + 1):
			var p: Vector2 = g.world_of(i, j)
			verts[n] = p.x
			verts[n + 1] = g.data[j * g.res + i]
			verts[n + 2] = p.y
			n += 3
	var indices := PackedInt32Array()
	var cut := PackedVector3Array()
	var check_holes: bool = holes.touches(area)
	for j: int in range(ir.position.y, mini(ir.end.y, g.res - 1)):
		for i: int in range(ir.position.x, mini(ir.end.x, g.res - 1)):
			if mask[j * g.res + i] == 1:
				var a: int = (j - ir.position.y) * w + (i - ir.position.x)
				if check_holes and holes.touches(Rect2(g.world_of(i, j), Vector2(g.cell, g.cell))):
					holes.cut_triangle(_vert(verts, a), _vert(verts, a + w), _vert(verts, a + 1), cut)
					holes.cut_triangle(_vert(verts, a + 1), _vert(verts, a + w), _vert(verts, a + w + 1), cut)
				else:
					indices.append_array([a, a + w, a + 1, a + 1, a + w, a + w + 1])
	if indices.is_empty() and cut.is_empty():
		return false
	if not indices.is_empty():
		source.append_arrays(verts, indices)
	if not cut.is_empty():
		var cut_verts := PackedFloat32Array()
		var cut_indices := PackedInt32Array()
		for k: int in cut.size():
			cut_verts.append_array([cut[k].x, cut[k].y, cut[k].z])
			cut_indices.append(k)
		source.append_arrays(cut_verts, cut_indices)
	return true


func _vert(verts: PackedFloat32Array, k: int) -> Vector3:
	return Vector3(verts[k * 3], verts[k * 3 + 1], verts[k * 3 + 2])


func _min(a: PackedFloat32Array) -> float:
	var m: float = INF
	for v: float in a:
		m = minf(m, v)
	return m


func _max(a: PackedFloat32Array) -> float:
	var m: float = -INF
	for v: float in a:
		m = maxf(m, v)
	return m
