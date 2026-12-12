extends TestCase
## Ouvertures (feature openings) : registre et archétypes lisibles ; décisions déterministes
## (portes, fenêtres) et détail rechargé identique ; variété (modèles, états, volets, rideaux) ;
## battants : pas de collisionneur statique (le navmesh passe par les portes fermées, chemin
## vérifié à travers chaque porte fermée), interaction (ouvrir, fermer), blocage contre un
## obstacle ; chaque passage franchissable à pied dans les deux sens, porte fermée au départ,
## par un corps qui pousse la porte (comme la créature) ; mesures.

const Ground := preload("res://tests/house_test_ground.gd")
const SEEDS: Array[int] = [1, 7, 42]


func run(tree: SceneTree) -> void:
	_check_registry()
	for s: int in SEEDS:
		await _check_determinism(tree, s)
	await _check_variety()
	await _check_door_physics(tree, 7)
	for s: int in [1, 42]:
		await _check_crossings(tree, s)
	await _check_navigation(tree, 42)
	await _measure(tree)


func _check_registry() -> void:
	check(OpeningsRegistry.doors().size() == OpeningsRegistry.DOORS.size(), "modèles de porte illisibles")
	check(OpeningsRegistry.windows().size() == OpeningsRegistry.WINDOWS.size(), "modèles de fenêtre illisibles")
	check(OpeningsRegistry.styles().size() == OpeningsRegistry.STYLES.size(), "styles d'ouvertures illisibles")
	for role: StringName in [&"interior", &"front", &"back", &"cellar", &"closet"]:
		var found: bool = false
		for a: DoorArchetype in OpeningsRegistry.doors():
			found = found or a.roles.has(String(role))
		check(found, "aucun modèle de porte pour le rôle %s" % role)
	for kind: StringName in [&"window", &"small", &"vent"]:
		var found: bool = false
		for a: WindowArchetype in OpeningsRegistry.windows():
			found = found or a.kinds.has(String(kind))
		check(found, "aucun modèle de fenêtre pour %s" % kind)
	check(OpeningsRegistry.style_for(&"inconnu") != null, "pas de style d'ouvertures par défaut")


func _plan_signature(ctx: HouseContext) -> String:
	var data: OpeningsData = OpeningsData.of(ctx)
	var parts: PackedStringArray = []
	for d: OpeningsData.DoorInfo in data.doors:
		parts.append("%s %s %d %.4f %s %s" % [d.role, d.arch.id, d.state, d.angle, d.closed_xf, d.fixed_xf])
	for w: OpeningsData.WindowInfo in data.windows:
		parts.append("%s %s %s %s %s %s %d %d" % [w.arch.id, w.pane_states, w.shutter, w.shutter_states, w.shutter_angles, w.curtain != null, w.curtain_state, w.boards])
	return "|".join(parts)


func _openings_detail(house: ProceduralHouse) -> String:
	var root: Node = house.get_node_or_null("Detail/Openings")
	if root == null:
		return "aucun"
	var parts: PackedStringArray = []
	for node: Node in root.get_children():
		var line: String = "%s %s" % [node.name, (node as Node3D).transform]
		if node is MultiMeshInstance3D:
			var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
			line += " %d" % mm.instance_count
			for i: int in mm.instance_count:
				line += str(mm.get_instance_transform(i).origin)
		if node is MeshInstance3D:
			var m: Mesh = (node as MeshInstance3D).mesh
			var verts: int = 0
			for i: int in m.get_surface_count():
				verts += m.surface_get_array_len(i)
			check(verts > 0, "détail des ouvertures : maillage fusionné vide (%s)" % node.name)
			line += " %d surfaces %d sommets" % [m.get_surface_count(), verts]
		parts.append(line)
	return "|".join(parts)


func _check_determinism(tree: SceneTree, s: int) -> void:
	var sigs: PackedStringArray = []
	var details: PackedStringArray = []
	for k: int in 2:
		var house := ProceduralHouse.new()
		house.house_seed = s
		tree.root.add_child(house)
		check(OpeningsData.of(house.ctx) != null, "graine %d : données d'ouvertures non publiées" % s)
		sigs.append(_plan_signature(house.ctx))
		details.append(_openings_detail(house))
		house.unload_detail()
		await house.load_detail()
		check(_openings_detail(house) == details[k], "graine %d : détail des ouvertures rechargé différent" % s)
		house.queue_free()
		await tree.process_frame
	check(sigs[0] == sigs[1], "graine %d : ouvertures non déterministes" % s)
	check(details[0] == details[1], "graine %d : détail des ouvertures non déterministe" % s)


## Variété sur 40 maisons (plans seulement, sans nœuds).
func _check_variety() -> void:
	var states: Dictionary = {}
	var archs: Dictionary = {}
	var warchs: Dictionary = {}
	var shutters: int = 0
	var curtains: int = 0
	var broken_panes: int = 0
	var doors: int = 0
	for s: int in range(200, 240):
		var ctx := HouseContext.new(s)
		ctx.max_basement_depth = 100.0
		for f: HouseFeature in HouseFeatures.create():
			await f.plan(ctx)
			if f.id() == &"openings":
				break
		var data: OpeningsData = OpeningsData.of(ctx)
		for d: OpeningsData.DoorInfo in data.doors:
			states[d.state] = int(states.get(d.state, 0)) + 1
			archs[d.arch.id] = true
			doors += 1
		for w: OpeningsData.WindowInfo in data.windows:
			warchs[w.arch.id] = true
			shutters += 1 if w.shutter != &"" else 0
			curtains += 1 if w.curtain != null else 0
			for p: int in w.pane_states:
				broken_panes += 1 if p >= OpeningsData.PANE_SHARDS else 0
	print("ouvertures sur 40 maisons : %d portes, états %s, %d modèles de porte, %d de fenêtre, %d fenêtres à volets, %d à rideaux, %d carreaux cassés" % [
		doors, states, archs.size(), warchs.size(), shutters, curtains, broken_panes])
	check(states.size() >= 5, "trop peu d'états de porte : %s" % states)
	check(archs.size() >= 6, "trop peu de modèles de porte : %d" % archs.size())
	check(warchs.size() >= 5, "trop peu de modèles de fenêtre : %d" % warchs.size())
	check(shutters > 0 and curtains > 0 and broken_panes > 0, "ni volets, ni rideaux, ni vitres cassées")


## Battant : corps non statique, interaction, blocage contre un obstacle.
func _check_door_physics(tree: SceneTree, s: int) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	await physics_frames(tree, 2)
	var data: OpeningsData = OpeningsData.of(house.ctx)
	var info: OpeningsData.DoorInfo = null
	for d: OpeningsData.DoorInfo in data.doors:
		var body: Node = d.door
		check(body == null or not body is StaticBody3D, "battant statique : il fermerait le navmesh")
		if info == null and d.door != null and not d.door.fixed and d.role == &"interior":
			info = d
	check(info != null, "graine %d : aucune porte intérieure à battant" % s)
	if info == null:
		scene.queue_free()
		return
	var door: HouseDoor = info.door
	door.snap(0.0)
	var it: Interactable = Interactable.of(door)
	check(it != null and it.prompt.begins_with("Ouvrir"), "porte fermée sans interaction « Ouvrir » (%s)" % (it.prompt if it != null else "aucune"))
	var user := Node3D.new()
	scene.add_child(user)
	it.interact(user)
	await physics_frames(tree, 240)
	check(door.angle > deg_to_rad(60.0), "porte non ouverte par l'interaction (%.0f°)" % rad_to_deg(door.angle))
	check(it.prompt.begins_with("Fermer"), "invite non mise à jour : %s" % it.prompt)
	it.interact(user)
	await physics_frames(tree, 240)
	check(door.angle < deg_to_rad(1.0), "porte non refermée (%.0f°)" % rad_to_deg(door.angle))
	# Obstacle dans l'arc d'ouverture, à 45° : le battant s'arrête contre lui.
	var pivot: Vector3 = house.to_global(info.closed_xf.origin)
	var mid: Transform3D = house.global_transform * door.pose(deg_to_rad(45.0))
	var probe: Vector3 = mid * Vector3(info.hand * info.leaf_size.x * 0.7, 1.0, -info.leaf_size.z * 0.5)
	var box := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.12, 0.6, 0.12)
	cs.shape = shape
	box.add_child(cs)
	scene.add_child(box)
	box.global_position = probe
	var hits: Array[Object] = []
	door.blocked.connect(func(by: Object) -> void: hits.append(by))
	await physics_frames(tree, 2)
	door.open(deg_to_rad(90.0))
	await physics_frames(tree, 240)
	check(not hits.is_empty() and hits[0] == box, "battant non arrêté par l'obstacle")
	check(door.angle > deg_to_rad(10.0) and door.angle < deg_to_rad(45.0), "battant arrêté à %.0f° (obstacle à 45°)" % rad_to_deg(door.angle))
	check(pivot.distance_to(house.to_global(door.transform.origin)) < 0.001, "le battant a quitté ses gonds")
	scene.queue_free()
	await tree.process_frame


## Chaque porte à battant de la maison, fermée au départ, franchie dans les deux sens par un
## corps qui marche vers elle (comme la créature) ; les battants sortis d'un gond laissent passer.
func _check_crossings(tree: SceneTree, s: int) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	Ground.make(scene, house.plan)
	var walker := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	walker.add_child(cs)
	scene.add_child(walker)
	var data: OpeningsData = OpeningsData.of(house.ctx)
	var crossed: int = 0
	var total: int = 0
	var opened: int = 0
	for info: OpeningsData.DoorInfo in data.doors:
		var o: HousePlan.Opening = info.opening
		var fp: FloorPlan = house.plan.levels[o.level]
		if o.room_b < 0:
			continue
		for dir: float in [1.0, -1.0]:
			if info.door != null:
				info.door.snap(0.0)
			var n := Vector3(0, 0, dir) if o.along_x else Vector3(dir, 0, 0)
			var c := Vector3(o.center, fp.floor_y + 0.02, o.line) if o.along_x else Vector3(o.line, fp.floor_y + 0.02, o.center)
			var start: Vector3 = c - n * 0.8
			var from_room: int = fp.room_at(Vector2(start.x, start.z))
			var other: int = o.room_b if from_room == o.room_a else o.room_a
			walker.global_position = house.to_global(start)
			walker.velocity = Vector3.ZERO
			await physics_frames(tree, 2)
			var gn: Vector3 = house.global_transform.basis * n
			for f: int in 150:
				walker.velocity = Vector3(gn.x * 1.4, walker.velocity.y - 9.8 / 120.0, gn.z * 1.4)
				walker.move_and_slide()
				await tree.physics_frame
			var lp: Vector3 = house.to_local(walker.global_position)
			total += 1
			if fp.room_at(Vector2(lp.x, lp.z)) == other and absf(lp.y - fp.floor_y) < 0.2:
				crossed += 1
			else:
				check(false, "graine %d : porte %s (%s) non franchie de %d vers %d, arrêt en %s" % [
					s, info.arch.id, OpeningsData.DOOR_STATE_NAMES[info.state], from_room, other, lp])
			if info.door != null and not info.door.fixed and info.door.is_open():
				opened += 1
	print("graine %d : %d/%d passages franchis à pied, %d portes poussées" % [s, crossed, total, opened])
	scene.queue_free()
	await tree.process_frame


## Navmesh cuit avec toutes les portes fermées : un chemin court traverse chaque porte.
func _check_navigation(tree: SceneTree, s: int) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	var data: OpeningsData = OpeningsData.of(house.ctx)
	var closed: int = 0
	for d: OpeningsData.DoorInfo in data.doors:
		if d.door != null and not d.door.fixed:
			d.door.snap(0.0)
			closed += 1
	await physics_frames(tree, 2)
	Ground.make(scene, house.plan)
	var map: RID = scene.get_world_3d().navigation_map
	Ground.make_navigation(scene, house)
	var mine: Array[RID] = []
	for node: Node in scene.find_children("*", "NavigationRegion3D", false, false):
		mine.append((node as NavigationRegion3D).get_rid())
	var inside: Vector3 = house.get_entrance_transform().origin
	check(await wait_real(tree, func() -> bool:
		return NavigationServer3D.map_get_iteration_id(map) > 0 and mine.has(NavigationServer3D.map_get_closest_point_owner(map, inside)), 30.0),
		"carte de navigation jamais mise à jour")
	var ok: int = 0
	var tested: int = 0
	for d: OpeningsData.DoorInfo in data.doors:
		var o: HousePlan.Opening = d.opening
		if d.door == null or d.door.fixed or o.room_b < 0:
			continue
		var fp: FloorPlan = house.plan.levels[o.level]
		var n := Vector3(0, 0, 1) if o.along_x else Vector3(1, 0, 0)
		var c := Vector3(o.center, fp.floor_y, o.line) if o.along_x else Vector3(o.line, fp.floor_y, o.center)
		var a: Vector3 = NavigationServer3D.map_get_closest_point(map, house.to_global(c - n * 0.6))
		var b: Vector3 = NavigationServer3D.map_get_closest_point(map, house.to_global(c + n * 0.6))
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, a, b, true)
		var length: float = 0.0
		for i: int in range(1, path.size()):
			length += path[i].distance_to(path[i - 1])
		tested += 1
		if not path.is_empty() and path[path.size() - 1].distance_to(b) < 0.3 and length < 2.0:
			ok += 1
		else:
			check(false, "graine %d : pas de chemin court à travers la porte fermée %s (%.2f, %.2f), longueur %.1f" % [s, d.arch.id, o.center, o.line, length])
	print("navigation : %d/%d portes fermées traversées par un chemin (%d battants fermés)" % [ok, tested, closed])
	scene.free()
	await physics_frames(tree, 3)


func _measure(tree: SceneTree) -> void:
	var t0: int = Time.get_ticks_usec()
	var house := ProceduralHouse.new()
	house.house_seed = 77
	tree.root.add_child(house)
	var total_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	var ctx: HouseContext = house.ctx
	var nodes: int = house.get_node("Generated/Openings").get_child_count()
	var dnodes: int = house.get_node("Detail/Openings").get_child_count()
	var data: OpeningsData = OpeningsData.of(ctx)
	print("ouvertures (graine 77) : %d portes, %d fenêtres ; plan %.1f ms, build %.1f ms, détail %.1f ms (maison entière %.0f ms) ; %d nœuds permanents, %d nœuds de détail ; %d maillages partagés en cache" % [
		data.doors.size(), data.windows.size(), ctx.timings.get("openings/plan", 0.0), ctx.timings.get("openings/build", 0.0),
		ctx.timings.get("openings/detail", 0.0), total_ms, nodes, dnodes, OpeningMesh.cache_size()])
	check(dnodes < 80, "trop de nœuds de détail pour les ouvertures : %d" % dnodes)
	house.queue_free()
	await tree.process_frame
