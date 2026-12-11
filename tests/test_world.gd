extends TestCase
## Monde complet sur 10 graines : déterminisme, établissements reliés au réseau routier,
## aucune maison sur une route ni dans l'eau, sous-sols au-dessus de l'eau et dégagés du terrain,
## apparition sur le sol (et sur une route),
## monstres du registre posés selon leur def (et à l'identique), temps de génération par étape.

const SEEDS: Array[int] = [1, 2, 3, 7, 42, 99, 123, 777, 2024, 31337]


func run(tree: SceneTree) -> void:
	var totals: Dictionary = {}
	var basements: Array[int] = [0, 0, 0]
	var uppers: Array[int] = [0, 0, 0]
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var t0: int = Time.get_ticks_msec()
		var ctx: GenContext = await GenPipeline.run(s, root)
		var ms: int = Time.get_ticks_msec() - t0
		# Les monstres bougent dès les premières images : positions d'apparition relevées tout de suite.
		var placed: String = _monster_signature(ctx)
		_check_monsters(ctx, s)
		await physics_frames(tree, 2)
		var sig: String = _signature(ctx, root)
		_check_roads(ctx, s)
		_check_houses(ctx, s)
		_check_house_levels(ctx, root, s, basements, uppers)
		_check_spawn(ctx, root, s)
		for k: String in ctx.timings:
			totals[k] = float(totals.get(k, 0.0)) + float(ctx.timings[k])
		print("graine %d : %d ms | %s | routes %d (%.0f m) | eau %.2f" % [s, ms, _describe(ctx), ctx.roads.paths.size(), ctx.roads.total_length(), ctx.water_level])
		root.queue_free()
		await tree.process_frame
		# Déterminisme : même graine, même monde.
		var root2 := Node3D.new()
		tree.root.add_child(root2)
		var ctx2: GenContext = await GenPipeline.run(s, root2)
		var placed2: String = _monster_signature(ctx2)
		await tree.process_frame
		var sig2: String = _signature(ctx2, root2)
		check(sig2 == sig, "graine %d : deux générations différentes (%s)" % [s, _first_diff(sig, sig2)])
		check(placed2 == placed, "graine %d : monstres placés différemment (%s / %s)" % [s, placed, placed2])
		root2.queue_free()
		await tree.process_frame
	var parts: PackedStringArray = []
	var sum: float = 0.0
	for k: String in totals:
		parts.append("%s %.0f" % [k, totals[k] / SEEDS.size()])
		sum += totals[k] / SEEDS.size()
	print("temps moyen par étape (ms) : %s | total %.0f ms" % [", ".join(parts), sum])
	print("maisons : sous-sol aucun/partiel/total %s, étages 0/1/2 %s" % [basements, uppers])
	check(basements[1] > 0 and basements[2] > 0 and uppers[1] > 0 and uppers[2] > 0, "pas de sous-sol ou d'étage dans les mondes")


func _describe(ctx: GenContext) -> String:
	var out: PackedStringArray = []
	for st: Settlement in ctx.settlements:
		out.append(st.describe())
	return ", ".join(out)


## Chaque établissement est relié à tous les autres par le réseau, et chaque route
## d'accès part bien d'un point de raccordement.
func _check_roads(ctx: GenContext, s: int) -> void:
	var n: int = ctx.settlements.size()
	check(n >= 4, "graine %d : seulement %d établissements" % [s, n])
	var parent: Array[int] = []
	for i: int in n:
		parent.append(i)
	for p: RoadNetwork.RoadPath in ctx.roads.paths:
		if p.from_settlement < 0 or p.to_settlement < 0:
			continue
		if p.from_settlement != p.to_settlement:
			var a: Settlement = ctx.settlements[p.from_settlement]
			var b: Settlement = ctx.settlements[p.to_settlement]
			check(_near_anchor(a, p.points[0]), "graine %d : route qui ne part pas de %s" % [s, a.describe()])
			check(_near_anchor(b, p.points[p.points.size() - 1]), "graine %d : route qui n'arrive pas à %s" % [s, b.describe()])
		parent[_find(parent, p.from_settlement)] = _find(parent, p.to_settlement)
	for i: int in n:
		check(_find(parent, i) == _find(parent, 0), "graine %d : %s non relié au réseau" % [s, ctx.settlements[i].describe()])
		# Une maison isolée doit avoir une route qui arrive devant sa façade.
		var st: Settlement = ctx.settlements[i]
		for anchor: Vector2 in st.anchors:
			if st.kind == Settlement.Kind.ISOLATED:
				check(ctx.roads.edge_distance(anchor) < 0.0, "graine %d : pas de route devant %s" % [s, st.describe()])


func _near_anchor(st: Settlement, p: Vector2) -> bool:
	for a: Vector2 in st.anchors:
		if a.distance_to(p) < 1.0:
			return true
	return false


func _find(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


## Emprise de chaque maison (+30 cm) : hors chaussée et au sec.
func _check_houses(ctx: GenContext, s: int) -> void:
	for lot: Lot in ctx.all_lots():
		check(lot.footprint.has_area(), "graine %d : lot sans maison" % s)
		check(lot.height >= ctx.water_level + 0.3, "graine %d : maison %d trop basse (%.2f, eau %.2f)" % [s, lot.house_seed, lot.height, ctx.water_level])
		var f: Rect2 = lot.footprint.grow(0.3)
		var on_road: int = 0
		var wet: int = 0
		var x: float = f.position.x
		while x <= f.end.x:
			var z: float = f.position.y
			while z <= f.end.y:
				var p: Vector2 = lot.to_world(Vector2(x, z))
				if ctx.roads.edge_distance(p) < 0.0:
					on_road += 1
				if ctx.height.sample(p) < ctx.water_level + 0.3:
					wet += 1
				z += 0.5
			x += 0.5
		check(on_road == 0, "graine %d : maison %d sur une route (%d points)" % [s, lot.house_seed, on_road])
		check(wet == 0, "graine %d : maison %d dans l'eau (%d points)" % [s, lot.house_seed, wet])


## Niveaux des maisons posées : dessous du sous-sol au-dessus de l'eau ; rayons verticaux : le
## sol d'une pièce de chaque niveau est un plancher de la maison (pas le terrain, ni rien entre
## deux), et à côté de la maison on retombe sur le terrain.
func _check_house_levels(ctx: GenContext, root: Node3D, s: int, basements: Array[int], uppers: Array[int]) -> void:
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	for node: Node in root.find_children("*", "ProceduralHouse", true, false):
		var house: ProceduralHouse = node
		var plan: HousePlan = house.plan
		basements[plan.basement] += 1
		uppers[plan.uppers] += 1
		var bottom: float = house.global_position.y + plan.levels[0].slab_bottom()
		check(plan.basement == HousePlan.Basement.NONE or bottom > ctx.water_level, "graine %d : sous-sol de %s sous l'eau (%.2f, eau %.2f)" % [s, house.name, bottom, ctx.water_level])
		for fp: FloorPlan in plan.levels:
			var room: HousePlan.Room = fp.rooms[0]
			for r: HousePlan.Room in fp.rooms:
				if r.type != HousePlan.RoomType.STAIRS:
					room = r
					break
			var c: Vector2 = _solid_point(house, room)
			var top: Vector3 = house.to_global(Vector3(c.x, fp.floor_y + 1.0, c.y))
			# (Les meubles sont ignorés.)
			var query := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 1.5)
			var props: CollisionObject3D = house.find_child("PropCollision", true, false) as CollisionObject3D
			if props != null:
				query.exclude = [props.get_rid()]
			var hit: Dictionary = space.intersect_ray(query)
			var ok: bool = not hit.is_empty() and house.is_ancestor_of(hit["collider"]) and absf((hit["position"] as Vector3).y - (top.y - 1.0)) < 0.1
			check(ok, "graine %d : %s, %s : pas de plancher sous %s (%s)" % [s, house.name, FloorPlan.KIND_NAMES[fp.kind], top, (hit["collider"] as Node).name if not hit.is_empty() else "rien"])
		# Dehors, à 3 m du bord (au-delà d'un perron) : le terrain.
		var b: Rect2 = plan.bounds()
		var side: Vector3 = house.to_global(Vector3(b.end.x + 3.0, 6.0, b.get_center().y))
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(side, side + Vector3.DOWN * 14.0))
		check(not hit.is_empty() and not house.is_ancestor_of(hit["collider"]), "graine %d : pas de terrain à côté de %s" % [s, house.name])


## Un rayon vertical au point d'apparition touche le sol du terrain, à la bonne hauteur.
func _check_spawn(ctx: GenContext, root: Node3D, s: int) -> void:
	var o: Vector3 = ctx.spawn.origin
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(o + Vector3.UP * 3.0, o + Vector3.DOWN * 3.0))
	check(not hit.is_empty(), "graine %d : rien sous le point d'apparition %s" % [s, o])
	if not hit.is_empty():
		var pos: Vector3 = hit["position"]
		check(absf(pos.y - o.y) < 0.2, "graine %d : apparition à %.2f m du sol" % [s, o.y - pos.y])
		check(hit["collider"] is TerrainBody, "graine %d : apparition sur %s, pas sur le terrain" % [s, hit["collider"]])
	check(o.y > ctx.water_level, "graine %d : apparition sous l'eau" % s)
	check(ctx.roads.edge_distance(Vector2(o.x, o.z)) < 0.0, "graine %d : apparition hors route" % s)


## Autant de monstres que le registre en demande, chacun sur une route, à la distance minimale
## de sa def du point d'apparition du joueur.
func _check_monsters(ctx: GenContext, s: int) -> void:
	var expected: int = 0
	for def: MonsterDef in MonsterRegistry.DEFS:
		expected += def.count
	check(ctx.monsters.size() == expected, "graine %d : %d monstres pour %d attendus" % [s, ctx.monsters.size(), expected])
	var i: int = 0
	for def: MonsterDef in MonsterRegistry.DEFS:
		for k: int in def.count:
			if i >= ctx.monsters.size():
				return
			var m: Vector3 = ctx.monsters[i].global_position
			i += 1
			var o: Vector3 = ctx.spawn.origin
			var d: float = Vector2(m.x - o.x, m.z - o.z).length()
			check(d >= def.min_player_distance, "graine %d : %s à %.1f m du joueur" % [s, def.id, d])
			check(ctx.roads.edge_distance(Vector2(m.x, m.z)) < 0.0, "graine %d : %s hors route" % [s, def.id])


func _monster_signature(ctx: GenContext) -> String:
	var parts: PackedStringArray = []
	for m: Monster in ctx.monsters:
		parts.append("%s %s" % [m.name, m.global_transform])
	return " | ".join(parts)


## Empreinte du résultat : relief, établissements, routes, maisons, végétation, apparition.
func _signature(ctx: GenContext, root: Node3D) -> String:
	var parts: PackedStringArray = []
	parts.append(str(hash(ctx.height.data)))
	parts.append(str(ctx.water_level))
	for st: Settlement in ctx.settlements:
		for lot: Lot in st.lots:
			parts.append("%s/%s/%d/%s" % [lot.center, lot.yaw, lot.house_seed, lot.footprint])
	for p: RoadNetwork.RoadPath in ctx.roads.paths:
		parts.append(str(hash(p.points)) + str(hash(p.kinds)))
	var instances: int = 0
	var xsum := Vector3.ZERO
	for node: Node in root.find_children("*", "MultiMeshInstance3D", true, false):
		# Détail des maisons : streamé selon le temps disponible, hors de la signature du monde.
		if _in_house(node):
			continue
		var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
		instances += mm.instance_count
		for i: int in mm.instance_count:
			xsum += mm.get_instance_transform(i).origin
	parts.append("%d/%s" % [instances, xsum])
	parts.append(str(ctx.spawn))
	return "|".join(parts)


func _in_house(node: Node) -> bool:
	var n: Node = node.get_parent()
	while n != null:
		if n is ProceduralHouse:
			return true
		n = n.get_parent()
	return false


## Première partie de signature qui diffère (diagnostic).
func _first_diff(a: String, b: String) -> String:
	var pa: PackedStringArray = a.split("|")
	var pb: PackedStringArray = b.split("|")
	for i: int in mini(pa.size(), pb.size()):
		if pa[i] != pb[i]:
			return "partie %d/%d : %s != %s" % [i, pa.size(), pa[i].left(80), pb[i].left(80)]
	return "%d parties != %d" % [pa.size(), pb.size()]


## Point de sondage du plancher d'une pièce : son centre, ou, si un trou du plancher le couvre
## (dégâts : trou, plancher pourri ou affaissé, tous retirés de la région du sol), le premier point
## d'une grille de 0,25 m resté plein. Un trou de dégâts n'est donc pas pris pour un plancher absent.
func _solid_point(house: ProceduralHouse, room: HousePlan.Room) -> Vector2:
	var c: Vector2 = room.rect.get_center()
	if house.ctx == null or room.uid >= house.ctx.floors.size():
		return c
	var region: SurfaceRegion = house.ctx.floors[room.uid]
	if region.has_point(c):
		return c
	var r: Rect2 = room.rect.grow(-0.4)
	var x: float = r.position.x
	while x <= r.end.x:
		var z: float = r.position.y
		while z <= r.end.y:
			var p := Vector2(x, z)
			if region.has_point(p) and region.has_point(p + Vector2(0.3, 0.0)) and region.has_point(p - Vector2(0.3, 0.0)) and region.has_point(p + Vector2(0.0, 0.3)) and region.has_point(p - Vector2(0.0, 0.3)):
				return p
			z += 0.25
		x += 0.25
	return c
