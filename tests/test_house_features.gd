extends TestCase
## Pipeline de features d'une maison :
## - registre (HouseFeatures.ORDER : ordre attendu, un dossier par feature) et archétypes (styles,
##   pièces, événements valides ; règles de placement connues) ;
## - déterminisme : deux constructions de la même graine donnent la même maison (plan, histoire,
##   murs, régions, meubles, decals, maillages) ; le détail rechargé est identique ;
## - points d'extension des dégâts : une feature insérée après « damage » perce un plancher,
##   un mur et un toit ; la géométrie et les collisions en tiennent compte, les meubles évitent le trou ;
## - cohérence : portes orientées (gonds, sens d'ouverture), zones mouillées du sous-sol,
##   matériaux extérieurs mouillables par la météo.

const EXPECTED: PackedStringArray = ["plan", "structure", "mine_hatch", "openings", "damage", "geometry", "lighting", "furniture", "decor", "loot_spots", "finalize"]
const SEEDS: Array[int] = [3, 42, 1074, 1222]


## Feature de test : trous dans un plancher, un mur et un toit (comme le ferait une feature de dégâts).
class PunchFeature:
	extends HouseFeature
	var floor_hole := Rect2()
	var floor_level: int = -1
	var breach: HousePlan.Opening
	var breach_wall: HouseWall
	var roof_hole := Rect2()
	## Aire pleine du pan avant le trou du test (les dégâts ont pu déjà le percer).
	var roof_area_before: float = 0.0

	func id() -> StringName:
		return &"test_punch"

	func plan(ctx: HouseContext) -> void:
		var fp: FloorPlan = ctx.plan.ground()
		for room: HousePlan.Room in fp.rooms:
			if room.type != HousePlan.RoomType.STAIRS and room.rect.size.x > 3.0 and room.rect.size.y > 3.0:
				var c: Vector2 = room.rect.get_center()
				floor_hole = Rect2(c - Vector2(0.6, 0.6), Vector2(1.2, 1.2))
				floor_level = fp.index
				ctx.punch_floor(fp.index, floor_hole, id())
				break
		for w: HouseWall in ctx.walls_of(fp.index):
			if w.exterior() or w.line.b - w.line.a < 3.0:
				continue
			var mid: float = (w.line.a + w.line.b) * 0.5
			var free: bool = true
			for o: HousePlan.Opening in w.openings:
				if o.u1() > mid - 0.6 and o.u0() < mid + 0.6:
					free = false
			if free:
				breach = w.add_breach(mid - 0.4, mid + 0.4, 0.6, 1.6)
				breach_wall = w
				break
		var slope: SurfaceRegion = ctx.roofs[0]
		var rb: HousePlan.RoofBlock = ctx.plan.roofs[0]
		var along: float = rb.rect.get_center().x if rb.ridge_along_x else rb.rect.get_center().y
		roof_hole = Rect2(along - 0.5, slope.half * 0.4, 1.0, 1.0)
		roof_area_before = RectOps.area(slope.rects())
		slope.add_hole(roof_hole)


func run(tree: SceneTree) -> void:
	_check_registry()
	for s: int in SEEDS:
		await _check_determinism(tree, s)
		await _check_extension(tree, s)


func _check_registry() -> void:
	var feats: Array[HouseFeature] = HouseFeatures.create()
	var ids: PackedStringArray = []
	for i: int in feats.size():
		ids.append(String(feats[i].id()))
		var path: String = HouseFeatures.ORDER[i].resource_path
		check(path == "res://procgen/house/features/%s/%s_feature.gd" % [ids[i], ids[i]], "feature %s hors de son dossier : %s" % [ids[i], path])
	check(ids == EXPECTED, "ordre des features : %s" % [ids])
	check(HouseArchetypes.styles().size() == HouseArchetypes.STYLES.size(), "styles illisibles")
	for st: HouseStyle in HouseArchetypes.styles():
		check(st != null and st.id != &"" and st.weight > 0.0, "style invalide")
		for opts: Array[Dictionary] in [st.exterior, st.roof, st.living_walls, st.wood_floors]:
			for o: Dictionary in opts:
				check(HouseMaterials.base(str(o["m"])) != null, "style %s : matériau %s introuvable" % [st.id, o["m"]])
	var rule_scripts: Array[Script] = PlacementRules.ALL
	for a: RoomArchetype in HouseArchetypes.rooms():
		check(a != null and a.id != &"", "archétype de pièce invalide")
		var stack: Array[FurnitureRule] = a.furniture.duplicate()
		while not stack.is_empty():
			var r: FurnitureRule = stack.pop_back()
			for pr: PlacementRule in [r.placement, r.alt_placement, r.fallback]:
				if pr != null:
					check(rule_scripts.has(pr.get_script()), "%s : règle de placement non enregistrée %s" % [a.id, pr.get_script().resource_path])
			for m: String in r.models:
				check(FurnitureModels.info(StringName(m)) != null, "%s : modèle inconnu %s" % [a.id, m])
			check(not r.models.is_empty() or r.catalog_category != &"", "%s : règle sans modèle" % a.id)
			stack.append_array(r.children)
	# Chaque type de pièce du plan a au moins un archétype.
	for t: int in HousePlan.TYPE_NAMES.size():
		var found: bool = false
		for a: RoomArchetype in HouseArchetypes.rooms():
			found = found or a.room_type == t
		check(found, "aucun archétype pour %s" % HousePlan.TYPE_NAMES[t])
	check(HouseArchetypes.events().size() == HouseArchetypes.EVENTS.size(), "événements illisibles")


func _check_determinism(tree: SceneTree, s: int) -> void:
	var sigs: PackedStringArray = []
	var details: PackedStringArray = []
	for k: int in 2:
		var house := ProceduralHouse.new()
		house.house_seed = s
		tree.root.add_child(house)
		sigs.append(_signature(house))
		details.append(_detail_signature(house))
		# Détail déchargé puis rechargé : identique.
		house.unload_detail()
		check(not house.detail_loaded and house.get_node_or_null("Detail") == null, "graine %d : détail non déchargé" % s)
		await house.load_detail()
		check(_detail_signature(house) == details[k], "graine %d : détail rechargé différent" % s)
		_check_coherence(house, s)
		house.queue_free()
		await tree.process_frame
	check(sigs[0] == sigs[1], "graine %d : maison non déterministe" % s)
	check(details[0] == details[1], "graine %d : détail non déterministe" % s)


func _check_coherence(house: ProceduralHouse, s: int) -> void:
	var ctx: HouseContext = house.ctx
	for o: HousePlan.Opening in ctx.doors:
		check(o.room_swing == o.room_a or o.room_swing == o.room_b, "graine %d : porte sans pièce d'ouverture" % s)
		var r: Rect2 = ctx.plan.levels[o.level].rooms[o.room_swing].rect
		var c: float = r.get_center().y if o.along_x else r.get_center().x
		check(signf(c - o.line) == o.swing, "graine %d : sens d'ouverture faux" % s)
		check(absf(absf(o.handle_u() - o.hinge_u()) - (o.width - 0.08)) < 0.01, "graine %d : poignée mal placée" % s)
	if ctx.plan.basement != HousePlan.Basement.NONE:
		var b: FloorPlan = ctx.plan.levels[0]
		check(ctx.wetness_at(0, b.rooms[0].rect.get_center()) > 0.0, "graine %d : sous-sol sec" % s)
	var ext: MeshInstance3D = house.find_child("Exterior", true, false) as MeshInstance3D
	var wet: bool = false
	if ext != null:
		for i: int in ext.mesh.get_surface_count():
			var m: Material = ext.mesh.surface_get_material(i)
			wet = wet or (m is ShaderMaterial and (m as ShaderMaterial).shader == HouseMaterials.SHADER)
	check(wet, "graine %d : façade sans matériau mouillable" % s)


## Empreinte de la maison (hors détail).
func _signature(house: ProceduralHouse) -> String:
	var ctx: HouseContext = house.ctx
	var parts: PackedStringArray = [ctx.plan.describe(), ctx.history.describe(), str(ctx.walls.size())]
	for a: RoomArchetype in ctx.room_archetypes:
		parts.append(String(a.id) if a != null else "-")
	for w: HouseWall in ctx.walls:
		parts.append("%d/%d" % [w.openings.size(), w.segments.size()])
	for o: HousePlan.Opening in ctx.doors:
		parts.append("%s/%s" % [o.hinge, o.swing])
	for r: SurfaceRegion in ctx.floors:
		parts.append(str(r.rects()))
	for p: HouseProp in ctx.props:
		parts.append("%s %s" % [p.model, p.xf])
	for z: WetZone in ctx.wet_zones:
		parts.append("%s %s %s" % [z.level, z.rect, z.strength])
	var gen: Node = house.get_node("Generated")
	for node: Node in gen.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (node as MeshInstance3D).mesh
		var verts: int = 0
		for i: int in m.get_surface_count():
			verts += m.surface_get_array_len(i)
		parts.append("%s:%d" % [node.name, verts])
	for node: Node in gen.find_children("*", "CollisionShape3D", true, false):
		parts.append(str((node as CollisionShape3D).position))
	return "|".join(parts)


## Empreinte du détail chargé.
func _detail_signature(house: ProceduralHouse) -> String:
	var root: Node = house.get_node_or_null("Detail")
	if root == null:
		return "aucun"
	var parts: PackedStringArray = []
	for node: Node in root.find_children("*", "", true, false):
		var line: String = "%s %s" % [node.name, node.get_class()]
		if node is Node3D:
			line += " " + str((node as Node3D).transform)
		if node is MultiMeshInstance3D:
			var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
			for i: int in mm.instance_count:
				line += str(mm.get_instance_transform(i).origin)
		parts.append(line)
	return "|".join(parts)


func _check_extension(tree: SceneTree, s: int) -> void:
	var ctx := HouseContext.new(s)
	ctx.max_basement_depth = 100.0
	var feats: Array[HouseFeature] = HouseFeatures.create()
	var punch := PunchFeature.new()
	var at: int = 0
	for i: int in feats.size():
		if feats[i].id() == &"damage":
			at = i + 1
	feats.insert(at, punch)
	for f: HouseFeature in feats:
		await f.plan(ctx)
	var root := Node3D.new()
	tree.root.add_child(root)
	for f: HouseFeature in feats:
		var out := Node3D.new()
		out.name = String(f.id()).to_pascal_case()
		root.add_child(out)
		await f.build(ctx, out)
	await physics_frames(tree, 3)
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var label: String = "graine %d" % s
	# Plancher percé : un rayon vertical au centre du trou traverse la dalle.
	if punch.floor_level >= 0:
		var fp: FloorPlan = ctx.plan.levels[punch.floor_level]
		var c: Vector2 = punch.floor_hole.get_center()
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, fp.floor_y + 1.0, c.y), Vector3(c.x, fp.slab_bottom() - 0.05, c.y)))
		check(hit.is_empty(), "%s : plancher non percé (touché %s)" % [label, (hit["collider"] as Node).name if not hit.is_empty() else ""])
		for p: HouseProp in ctx.props:
			check(p.level != fp.index or not p.foot.intersects(punch.floor_hole.grow(-0.05)), "%s : meuble %s sur le trou" % [label, p.model])
		if fp.index > 0:
			var below: HousePlan.Room = ctx.plan.levels[fp.index - 1].rooms[ctx.plan.levels[fp.index - 1].room_at(c)] if ctx.plan.levels[fp.index - 1].room_at(c) >= 0 else null
			check(below == null or not ctx.ceilings[below.uid].has_point(c), "%s : plafond du dessous non percé" % label)
	else:
		print("%s : pas de pièce assez grande pour le trou" % label)
	# Mur percé : un rayon horizontal au centre du trou traverse le mur.
	if punch.breach != null:
		var w: HouseWall = punch.breach_wall
		var y: float = w.fp.floor_y + 1.1
		var a: Vector3 = w.point(punch.breach.center, w.line.p0 - 0.3, y)
		var b: Vector3 = w.point(punch.breach.center, w.line.p1 + 0.3, y)
		var q := PhysicsRayQueryParameters3D.create(a, b)
		var hit2: Dictionary = space.intersect_ray(q)
		check(hit2.is_empty() or not (hit2["collider"] as Node).name.begins_with("WallCollision"), "%s : mur non percé" % label)
	# Toit percé : son centre n'est plus plein et le pan a perdu de l'aire (au plus celle du trou :
	# un trou de dégâts posé avant a pu en couvrir une partie).
	var slope: SurfaceRegion = ctx.roofs[0]
	var lost: float = punch.roof_area_before - RectOps.area(slope.rects())
	check(not slope.has_point(punch.roof_hole.get_center()) and lost > -0.01 and lost <= punch.roof_hole.get_area() + 0.01, "%s : pan de toit non percé" % label)
	root.queue_free()
	await tree.process_frame
