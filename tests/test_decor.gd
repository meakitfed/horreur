extends TestCase
## Décor des maisons (procgen/house/features/decor) sur plusieurs graines :
## - registre : couches, décors de pièce, histoires valides ; règles de pose connues ;
## - déterminisme : même plan de décor pour la même graine, détail rechargé identique ;
## - répétition : assets distincts par maison, répétitions maximales, tableaux jamais en double
##   dans une maison et peu entre maisons ;
## - rien ne flotte : rayons vers le bas sur les vrais maillages des meubles (pas leurs boîtes) et
##   la collision du sol ; rien ne s'interpénètre (boîtes) ;
## - accessibilité : portes reliées malgré les objets solides, dégagement des portes libre,
##   escaliers vides ; pas de tableau à la cave ;
## - perf : temps de plan et de détail, draw calls du décor par maison.

const SEEDS: Array[int] = [3, 42, 1074, 1222, 7, 100, 5, 77, 2024, 31337, 11, 600]
## Genres qui se répètent naturellement (feuilles, éclats, bocaux, toiles d'araignée...).
const MULTI: PackedStringArray = ["@paper", "@cobweb", "@shard", "@debris", "@splinter", "@jar", "@nail", "@rod", "@curtain", "@flask", "@book", "@candle", "@cloth"]
const MAX_REPEAT := 4
const MAX_PLAN_MS := 400.0
const MAX_DRAWS := 450


func run(tree: SceneTree) -> void:
	_check_registry()
	await _check_determinism(tree, 42)
	var stats: Dictionary = {"distinct": 0, "items": 0, "paintings": 0, "plan_ms": 0.0, "detail_ms": 0.0, "draws": 0, "houses": 0}
	var art_houses: Dictionary = {}
	var stories: Dictionary = {}
	for s: int in SEEDS:
		await _check_house(tree, s, stats, art_houses, stories)
	var n: float = float(stats["houses"])
	var repeated_art: int = 0
	for k: StringName in art_houses:
		if int(art_houses[k]) > 1:
			repeated_art += 1
	print("décor : %d maisons, %.1f objets, %.1f assets distincts, %.1f tableaux par maison ; %d œuvres différentes, %d vues dans plusieurs maisons" % [
			n, stats["items"] / n, stats["distinct"] / n, stats["paintings"] / n, art_houses.size(), repeated_art])
	print("décor : plan %.1f ms, détail %.1f ms, %.0f draw calls par maison ; histoires %s" % [stats["plan_ms"] / n, stats["detail_ms"] / n, stats["draws"] / n, stories])
	check(stats["distinct"] / n >= 20.0, "trop peu d'assets distincts par maison : %.1f" % (stats["distinct"] / n))
	check(stats["paintings"] > 0, "aucun tableau")
	check(stories.size() >= 4, "histoires de pièce trop peu variées : %s" % stories)


func _check_registry() -> void:
	check(DecorRegistry.layers().size() == DecorRegistry.LAYERS.size(), "couches illisibles")
	for d: RoomDecor in DecorRegistry.rooms():
		check(d != null and d.id != &"" and not d.rooms.is_empty(), "décor de pièce invalide")
		if d != null:
			_check_rules(String(d.id), d.rules)
	for st: DecorStory in DecorRegistry.stories():
		check(st != null and st.id != &"", "histoire invalide")
		if st != null:
			_check_rules(String(st.id), st.rules)
	# Chaque pièce du catalogue utilisée par un archétype de pièce a un décor.
	for a: RoomArchetype in HouseArchetypes.rooms():
		if a.room_type == HousePlan.RoomType.STAIRS:
			continue
		var found: bool = false
		for d: RoomDecor in DecorRegistry.rooms():
			found = found or d.rooms.has(String(a.catalog_room))
		check(found, "pas de décor pour la pièce %s" % a.catalog_room)


func _check_rules(owner: String, rules: Array[DecorRule]) -> void:
	var stack: Array[DecorRule] = rules.duplicate()
	while not stack.is_empty():
		var r: DecorRule = stack.pop_back()
		check(r.placement != null, "%s/%s : sans règle de pose" % [owner, r.id])
		check(not r.categories.is_empty() or not r.models.is_empty(), "%s/%s : sans objet" % [owner, r.id])
		for m: String in r.models:
			if m.begins_with("@"):
				check(DecorMeshes.KINDS.has(m), "%s/%s : genre procédural inconnu %s" % [owner, r.id, m])
			else:
				check(AssetCatalog.load_default().get_entry(StringName(m)) != null, "%s/%s : modèle inconnu %s" % [owner, r.id, m])
		for c: String in r.categories:
			check(AssetTags.CATEGORIES.has(StringName(c)), "%s/%s : catégorie inconnue %s" % [owner, r.id, c])
		stack.append_array(r.children)


func _plan_signature(dp: DecorPlan) -> String:
	var parts: PackedStringArray = []
	for it: DecorItem in dp.items:
		parts.append("%s %s %s" % [it.key, it.xf, it.solid])
	for d: DecorPlan.DecalSpec in dp.decals:
		parts.append("%s %s %s" % [d.texture, d.xf, d.color])
	return "|".join(parts)


func _detail_signature(house: ProceduralHouse) -> String:
	var root: Node = house.get_node_or_null("Detail/Decor")
	if root == null:
		return "aucun"
	var parts: PackedStringArray = []
	for node: Node in root.get_children():
		var line: String = "%s %s" % [node.name, (node as Node3D).transform]
		if node is MultiMeshInstance3D:
			var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
			for i: int in mm.instance_count:
				line += str(mm.get_instance_transform(i).origin)
		parts.append(line)
	return "|".join(parts)


func _check_determinism(tree: SceneTree, s: int) -> void:
	var sigs: PackedStringArray = []
	var details: PackedStringArray = []
	for k: int in 2:
		var house := ProceduralHouse.new()
		house.house_seed = s
		tree.root.add_child(house)
		sigs.append(_plan_signature(DecorFeature.plan_of(house.ctx)))
		details.append(_detail_signature(house))
		house.unload_detail()
		await house.load_detail()
		check(_detail_signature(house) == details[k], "graine %d : décor rechargé différent" % s)
		house.queue_free()
		await tree.process_frame
	check(sigs[0] == sigs[1], "graine %d : plan du décor non déterministe" % s)
	check(details[0] == details[1], "graine %d : détail du décor non déterministe" % s)


func _check_house(tree: SceneTree, s: int, stats: Dictionary, art_houses: Dictionary, stories: Dictionary) -> void:
	var house := ProceduralHouse.new()
	house.house_seed = s
	tree.root.add_child(house)
	var ctx: HouseContext = house.ctx
	var dp: DecorPlan = DecorFeature.plan_of(ctx)
	var label: String = "graine %d" % s
	check(dp != null, "%s : pas de plan de décor" % label)
	if dp == null:
		house.queue_free()
		return
	stats["houses"] = int(stats["houses"]) + 1
	stats["plan_ms"] = float(stats["plan_ms"]) + float(ctx.timings.get("decor/plan", 0.0))
	stats["detail_ms"] = float(stats["detail_ms"]) + float(ctx.timings.get("decor/detail", 0.0))
	check(float(ctx.timings.get("decor/plan", 0.0)) < MAX_PLAN_MS, "%s : plan du décor trop long (%.0f ms)" % [label, ctx.timings.get("decor/plan", 0.0)])
	for uid: int in dp.stories:
		var st: StringName = dp.stories[uid]
		stories[st] = int(stories.get(st, 0)) + 1
	# Répétition.
	var counts: Dictionary = {}
	var arts: Dictionary = {}
	for it: DecorItem in dp.items:
		var k: String = String(it.key)
		if k.begins_with("@canvas|"):
			var art := StringName(k.substr(8))
			check(not arts.has(art), "%s : tableau %s en double" % [label, art])
			arts[art] = true
			continue
		if it.part or it.layer == &"dust":
			continue
		counts[it.key] = int(counts.get(it.key, 0)) + 1
	for art: StringName in arts:
		art_houses[art] = int(art_houses.get(art, 0)) + 1
	stats["paintings"] = int(stats["paintings"]) + arts.size()
	stats["distinct"] = int(stats["distinct"]) + counts.size() + arts.size()
	stats["items"] = int(stats["items"]) + dp.items.size()
	for key: StringName in counts:
		var multi: bool = false
		for m: String in MULTI:
			multi = multi or String(key).begins_with(m)
		if not multi:
			check(int(counts[key]) <= MAX_REPEAT, "%s : %s répété %d fois" % [label, key, counts[key]])
	# Draw calls du décor.
	var draws: int = 0
	var decor_root: Node = house.get_node_or_null("Detail/Decor")
	if decor_root != null:
		for n: Node in decor_root.get_children():
			if n is MeshInstance3D:
				draws += (n as MeshInstance3D).mesh.get_surface_count()
			elif n is MultiMeshInstance3D:
				draws += (n as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
			elif n is Decal:
				draws += 1
	stats["draws"] = int(stats["draws"]) + draws
	check(draws <= MAX_DRAWS, "%s : %d draw calls de décor" % [label, draws])
	await _check_physics(tree, house, dp, label)
	_check_access(ctx, dp, label)
	house.queue_free()
	await tree.process_frame


## Rien ne flotte (rayons sur les maillages réels des meubles et le sol), rien ne s'interpénètre.
func _check_physics(tree: SceneTree, house: ProceduralHouse, dp: DecorPlan, label: String) -> void:
	var ctx: HouseContext = house.ctx
	var body := StaticBody3D.new()
	house.add_child(body)
	for p: HouseProp in ctx.props:
		var info: FurnitureModels.ModelInfo = FurnitureModels.info(p.model)
		if info == null:
			continue
		for part: HouseMeshCache.Part in FurnitureModels.parts_of(info):
			var shape: ConcavePolygonShape3D = part.mesh.create_trimesh_shape()
			if shape == null:
				continue
			shape.backface_collision = true
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = p.xf * part.xf
			body.add_child(cs)
	await physics_frames(tree, 3)
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	for n: Node in house.find_children("*", "CollisionObject3D", true, false):
		var co: CollisionObject3D = n
		if co != body and (co.name == "PropCollision" or co.name == "DecorCollision" or co.get_parent().name == "Lighting" or String(co.get_path()).contains("/Detail/")):
			exclude.append(co.get_rid())
	var floating: int = 0
	var checked: int = 0
	for it: DecorItem in dp.items:
		if it.part or is_nan(it.base_y):
			continue
		checked += 1
		var y: float = it.base_y
		var pts: Array[Vector2] = [it.rest]
		var foot := Rect2(it.box.position.x, it.box.position.z, it.box.size.x, it.box.size.z)
		if y > ctx.level(it.level).floor_y + 0.05:
			var r: Rect2 = foot.grow(-minf(foot.size.x, foot.size.y) * 0.25)
			pts.append_array([r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)])
		for k: int in pts.size():
			var q: Vector2 = pts[k]
			var from: Vector3 = house.to_global(Vector3(q.x, y + 0.04, q.y))
			var to: Vector3 = house.to_global(Vector3(q.x, y - 0.12, q.y))
			var rq := PhysicsRayQueryParameters3D.create(from, to)
			rq.exclude = exclude
			var hit: Dictionary = space.intersect_ray(rq)
			var hy: float = house.to_local(hit["position"]).y if not hit.is_empty() else -INF
			var ok: bool = hy <= y + 0.02 and (k > 0 or hy >= y - 0.025)
			if not ok:
				floating += 1
				if floating <= 5:
					print("%s : %s (%s) appui à %.3f pour une base à %.3f (point %d)" % [label, it.key, it.layer, hy, y, k])
				break
	check(floating == 0, "%s : %d objet(s) sur %d mal posé(s)" % [label, floating, checked])
	# Interpénétration (boîtes réduites de 6 mm).
	var bad: int = 0
	var solid_items: Array[DecorItem] = []
	for it: DecorItem in dp.items:
		if not it.part and it.layer != &"dust":
			solid_items.append(it)
	for i: int in solid_items.size():
		var a: DecorItem = solid_items[i]
		var ba: AABB = DecorJob.shrink(a.box, 0.006)
		for j: int in range(i + 1, solid_items.size()):
			var b: DecorItem = solid_items[j]
			if a.level == b.level and ba.intersects(DecorJob.shrink(b.box, 0.006)):
				bad += 1
				if bad <= 5:
					print("%s : %s et %s se chevauchent" % [label, a.key, b.key])
		if String(a.key).begins_with("@rug"):
			continue
		for p: HouseProp in ctx.props:
			if p.level != a.level or not ba.intersects(p.box):
				continue
			var supported: bool = not is_nan(a.base_y) and p.foot.has_point(a.rest) and a.base_y >= p.box.position.y + 0.05
			if not supported:
				bad += 1
				if bad <= 5:
					print("%s : %s dans le meuble %s" % [label, a.key, p.model])
	check(bad == 0, "%s : %d interpénétration(s)" % [label, bad])
	body.queue_free()


## Accessibilité : portes de chaque pièce reliées malgré meubles et objets solides, rien au sol
## dans le dégagement des portes, escaliers vides, pas de tableau à la cave.
func _check_access(ctx: HouseContext, dp: DecorPlan, label: String) -> void:
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			var items: Array[DecorItem] = dp.items_in(fp.index, room.id)
			if room.type == HousePlan.RoomType.STAIRS:
				check(items.is_empty(), "%s : objets dans l'escalier" % label)
				continue
			var area: PlacementArea = FurnitureFeature.make_area(ctx, fp, room)
			for p: HouseProp in ctx.props:
				if p.level == fp.index and p.room == room.id and p.solid and p.box.position.y <= fp.floor_y + 0.03:
					area.solids.append(p.foot)
			var arch: RoomArchetype = ctx.archetype_of(room)
			var before: bool = area.navigable()
			var blocked: Array[Rect2] = area.holes.duplicate()
			for e: HouseReservations.Entry in ctx.reservations.in_room(fp.index, room.id, [&"door_clearance"] as Array[StringName]):
				blocked.append(Rect2(e.box.position.x, e.box.position.z, e.box.size.x, e.box.size.z))
			for it: DecorItem in items:
				var foot := Rect2(it.box.position.x, it.box.position.z, it.box.size.x, it.box.size.z)
				if it.solid:
					area.solids.append(foot)
				if not is_nan(it.base_y) and it.base_y < fp.floor_y + 0.05:
					for k: Rect2 in blocked:
						check(not k.intersects(foot.grow(-0.01)),
								"%s : %s dans le dégagement d'une porte ou sur un trou" % [label, it.key])
				if arch != null and arch.catalog_room == &"cellar":
					check(not String(it.key).begins_with("@canvas"), "%s : tableau à la cave" % label)
			# Seuls les objets du décor sont en cause (le mobilier seul peut déjà fermer une pièce).
			check(not before or area.navigable(), "%s : pièce %d/%d bloquée par le décor" % [label, fp.index, room.id])
