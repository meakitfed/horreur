extends TestCase
## Navmesh et monstres dans le monde généré : tuiles cuites, joueur et monstres sur le navmesh,
## chemins monstre -> joueur, et premier monstre -> chaque pièce de chaque maison.
## Temps de génération mesurés (distances et déterminisme des monstres : test_world).

const SEEDS: Array[int] = [1, 42, 777, 31337]


func run(tree: SceneTree) -> void:
	var nav_ms: float = 0.0
	var total_ms: float = 0.0
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var t0: int = Time.get_ticks_msec()
		var ctx: GenContext = await GenPipeline.run(s, root)
		var ms: int = Time.get_ticks_msec() - t0
		nav_ms += float(ctx.timings["navigation"])
		total_ms += ms
		var map: RID = root.get_world_3d().navigation_map
		var regions: Array[Node] = root.find_children("*", "NavigationRegion3D", true, false)
		await wait_navigation(tree, map, regions)
		var polys: int = 0
		for n: Node in regions:
			polys += (n as NavigationRegion3D).navigation_mesh.get_polygon_count()
		check(regions.size() > 0 and polys > 0, "graine %d : pas de navmesh" % s)
		check(not ctx.monsters.is_empty(), "graine %d : pas de monstre" % s)
		if ctx.monsters.is_empty():
			root.queue_free()
			continue
		var spawn: Vector3 = ctx.spawn.origin
		check(_gap(map, spawn) < 0.5, "graine %d : point d'apparition hors navmesh (%.2f m)" % [s, _gap(map, spawn)])
		# Chaque monstre est sur le navmesh et peut rejoindre le joueur.
		for monster: Monster in ctx.monsters:
			var p: Vector3 = monster.global_position
			check(_gap(map, p) < 0.5, "graine %d : %s hors navmesh (%.2f m)" % [s, monster.name, _gap(map, p)])
			var gap: float = _path_end_gap(map, NavigationServer3D.map_get_closest_point(map, p), spawn)
			check(gap < 0.5, "graine %d : chemin %s -> joueur incomplet (arrêt à %.1f m)" % [s, monster.name, gap])
		var mpos: Vector3 = ctx.monsters[0].global_position
		var flat: float = Vector2(mpos.x - spawn.x, mpos.z - spawn.z).length()
		var from: Vector3 = NavigationServer3D.map_get_closest_point(map, mpos)
		# Chaque pièce de chaque maison.
		# (Même plan que l'étape maisons : même graine, même profondeur de sous-sol permise.)
		var rooms: int = 0
		var reached: int = 0
		var by_kind: Array[int] = [0, 0, 0]
		for lot: Lot in ctx.all_lots():
			var plan := HousePlan.new(lot.house_seed, ProceduralHouse.basement_depth_for(lot.height, ctx.water_level))
			for fp: FloorPlan in plan.levels:
				for room: HousePlan.Room in fp.rooms:
					rooms += 1
					if _room_reached(map, from, lot, fp, room):
						reached += 1
						by_kind[fp.kind] += 1
					else:
						print("    graine %d : maison %d, %s pièce %d (%s) non atteinte" % [s, lot.house_seed, FloorPlan.KIND_NAMES[fp.kind], room.id, HousePlan.TYPE_NAMES[room.type]])
		check(rooms > 0 and reached == rooms, "graine %d : %d/%d pièces atteignables" % [s, reached, rooms])
		print("graine %d : génération %d ms (navigation %.0f ms, %d tuiles, %d polygones), créature à %.0f m, %d/%d pièces (sous-sol %d, rez-de-chaussée %d, étages %d)" % [
				s, ms, ctx.timings["navigation"], regions.size(), polys, flat, reached, rooms, by_kind[0], by_kind[1], by_kind[2]])
		root.queue_free()
		await tree.process_frame
	print("moyenne : génération %.0f ms, dont navigation %.0f ms" % [total_ms / SEEDS.size(), nav_ms / SEEDS.size()])


## Les régions et la carte se construisent en tâche de fond : attend que toutes les régions
## soient prêtes, puis deux itérations de la carte (la première a pu commencer avant elles).
## Délai en temps réel (60 s) : avec --fixed-fps, les images défilent plus vite que la cuisson.
static func wait_navigation(tree: SceneTree, map: RID, regions: Array[Node]) -> void:
	var map_iter: int = -1
	var deadline: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await tree.physics_frame
		if map_iter < 0:
			var ready: bool = true
			for n: Node in regions:
				if NavigationServer3D.region_get_iteration_id((n as NavigationRegion3D).get_rid()) == 0:
					ready = false
			if ready:
				map_iter = NavigationServer3D.map_get_iteration_id(map)
		elif NavigationServer3D.map_get_iteration_id(map) > map_iter + 1:
			return


## Écart horizontal entre un point et le navmesh.
func _gap(map: RID, p: Vector3) -> float:
	var q: Vector3 = NavigationServer3D.map_get_closest_point(map, p)
	return Vector2(q.x - p.x, q.z - p.z).length() + maxf(absf(q.y - p.y) - 0.5, 0.0)


## Distance entre la fin du chemin trouvé et la cible.
func _path_end_gap(map: RID, from: Vector3, to: Vector3) -> float:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = from
	q.target_position = to
	# Chemins de plus de 100 m : pas de limite au nombre de polygones parcourus (4096 par défaut).
	q.path_search_max_polygons = 0
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, res)
	var path: PackedVector3Array = res.path
	if path.is_empty():
		return INF
	return path[path.size() - 1].distance_to(to)


## Un point du navmesh au plancher de la pièce (grille de 7 x 7, du centre vers les bords) est
## relié à from. Un lit ou une table porte un bout de navmesh isolé : seul le plancher compte.
func _room_reached(map: RID, from: Vector3, lot: Lot, fp: FloorPlan, room: HousePlan.Room) -> bool:
	var y: float = lot.height + fp.floor_y
	var r: Rect2 = room.rect.grow(-0.15)
	var cands: Array[Vector4] = [] ## (distance au centre, x, y, z)
	for i: int in 7:
		for j: int in 7:
			var l := Vector2(lerpf(r.position.x, r.end.x, i / 6.0), lerpf(r.position.y, r.end.y, j / 6.0))
			var c: Vector2 = lot.to_world(l)
			var q: Vector3 = NavigationServer3D.map_get_closest_point(map, Vector3(c.x, y, c.y))
			var lq: Vector2 = lot.to_local(Vector2(q.x, q.z))
			if r.has_point(lq) and absf(q.y - y) < 0.25:
				cands.append(Vector4(lq.distance_to(room.rect.get_center()), q.x, q.y, q.z))
	cands.sort()
	for c: Vector4 in cands:
		if _path_end_gap(map, from, Vector3(c.y, c.z, c.w)) < 0.3:
			return true
	return false
