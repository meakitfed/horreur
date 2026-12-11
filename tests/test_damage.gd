extends TestCase
## Dégâts des maisons (procgen/house/features/damage) :
## - registre : archétypes lisibles, implémentations valides, ids uniques ;
## - sur des centaines de graines (passes plan seulement) : règles respectées (jamais dans la
##   cage d'escalier ni le dégagement d'une porte, trous ouverts assez grands pour tomber, petits
##   trous trop petits, trous du toit >= 15 cm avec le plafond percé dessous), accessibilité
##   préservée (portes de chaque pièce reliées malgré trous et planchers affaiblis, comme le
##   vérifie le mobilier), zones « sky » sous chaque trou du toit, déterminisme ;
## - maisons construites : chute dans un grand trou, petit trou infranchissable sans chute,
##   plancher affaibli qui cède sous le joueur simulé, colonne de pluie libre sous un trou du toit
##   (aucun maillage dans la colonne), navmesh qui exclut planchers affaiblis et trous ;
## - perf : temps des passes de la feature.

const Ground := preload("res://tests/house_test_ground.gd")
const PLAN_FEATURES: Array[Script] = [
	preload("res://procgen/house/features/plan/plan_feature.gd"),
	preload("res://procgen/house/features/structure/structure_feature.gd"),
	preload("res://procgen/house/features/openings/openings_feature.gd"),
	preload("res://procgen/house/features/damage/damage_feature.gd"),
]
const SEED_COUNT := 300

var _stats: Dictionary = {}


func run(tree: SceneTree) -> void:
	_check_registry()
	var found: Dictionary = {} ## propriété -> graine
	var plan_ms: float = 0.0
	for s: int in range(1, SEED_COUNT + 1):
		var t0: int = Time.get_ticks_usec()
		var ctx: HouseContext = await _plan(s)
		plan_ms += (Time.get_ticks_usec() - t0) / 1000.0
		_check_rules(ctx, s, found)
		if s % 50 == 0:
			await tree.process_frame
	print("dégâts sur %d graines : %s" % [SEED_COUNT, _stats])
	print("plan (4 features) : %.2f ms par maison en moyenne" % (plan_ms / SEED_COUNT))
	for s: int in [7, 123, 250]:
		check(_signature(await _plan(s)) == _signature(await _plan(s)), "graine %d : dégâts non déterministes" % s)
	for k: String in ["open", "blocked", "weak", "roof_open", "sag", "breach_floor"]:
		check(found.has(k), "aucune graine avec un dégât « %s » sur %d" % [k, SEED_COUNT])
	print("graines retenues : %s" % found)
	if found.has("open"):
		await _check_fall(tree, found["open"])
	if found.has("blocked"):
		await _check_blocked(tree, found["blocked"])
	if found.has("weak"):
		await _check_weak(tree, found["weak"])
	if found.has("roof_open"):
		await _check_rain(tree, found["roof_open"])
	await _check_perf(tree)


func _check_registry() -> void:
	var ids: Dictionary = {}
	check(DamageRegistry.all().size() == DamageRegistry.ARCHETYPES.size(), "archétypes de dégâts illisibles")
	for a: DamageArchetype in DamageRegistry.all():
		check(a.id != &"" and not ids.has(a.id), "archétype de dégâts sans id ou en double : %s" % a.id)
		ids[a.id] = true
		check(DamageRegistry.kind_of(a) is DamageKind, "%s : implémentation invalide" % a.id)
		check(a.size_min.x <= a.size_max.x and a.size_min.y <= a.size_max.y, "%s : tailles inversées" % a.id)


## Contexte après les passes plan de plan, structure, ouvertures et dégâts.
func _plan(s: int) -> HouseContext:
	var ctx := HouseContext.new(s)
	ctx.max_basement_depth = 100.0
	for sc: Script in PLAN_FEATURES:
		var f: HouseFeature = sc.new()
		await f.plan(ctx)
	return ctx


func _signature(ctx: HouseContext) -> String:
	var data: DamageData = ctx.data(&"damage")
	var parts: PackedStringArray = []
	for s: DamageSite in data.sites:
		parts.append(s.describe())
	for z: WetZone in ctx.wet_zones:
		parts.append("%d %s %.3f %s" % [z.level, z.rect, z.strength, z.source])
	return "|".join(parts)


func _check_rules(ctx: HouseContext, seed_: int, found: Dictionary) -> void:
	var data: DamageData = ctx.data(&"damage")
	check(data != null, "graine %d : pas de données de dégâts" % seed_)
	if data == null:
		return
	var label: String = "graine %d" % seed_
	var door_kinds: Array[StringName] = [&"door_clearance", &"stairs"]
	for s: DamageSite in data.sites:
		_stats[s.arch.id] = int(_stats.get(s.arch.id, 0)) + 1
		var t: DamageArchetype.Target = s.arch.target
		if t == DamageArchetype.Target.FLOOR:
			var fp: FloorPlan = ctx.plan.levels[s.level]
			check(s.level > 0, "%s : dégât de sol au niveau le plus bas" % label)
			check(fp.rooms[s.room].type != HousePlan.RoomType.STAIRS and not ctx.plan.cage.intersects(s.rect), "%s : %s dans l'escalier" % [label, s.arch.id])
			var box := AABB(Vector3(s.rect.position.x, fp.floor_y - 0.05, s.rect.position.y), Vector3(s.rect.size.x, 0.3, s.rect.size.y))
			var hits: Array[HouseReservations.Entry] = ctx.reservations.query(s.level, box, door_kinds)
			check(hits.is_empty(), "%s : %s dans le dégagement d'une porte ou l'escalier" % [label, s.arch.id])
			if s.open or s.weak:
				check(minf(s.rect.size.x, s.rect.size.y) >= 0.94, "%s : trou ouvert trop petit pour tomber %s" % [label, s.rect])
				found["open" if s.open else "weak"] = found.get("open" if s.open else "weak", seed_)
			if s.blocked:
				check(minf(s.rect.size.x, s.rect.size.y) <= 0.61, "%s : petit trou trop grand %s" % [label, s.rect])
				found["blocked"] = found.get("blocked", seed_)
			if s.arch.id == &"floor_sag":
				found["sag"] = found.get("sag", seed_)
		elif t == DamageArchetype.Target.ROOF and s.data.get("open", false) and s.level >= 0:
			check(minf(s.rect.size.x, s.rect.size.y) >= 0.15 and minf(s.below_rect.size.x, s.below_rect.size.y) >= 0.15, "%s : trou de toit trop petit" % label)
			var under: SurfaceRegion = ctx.ceilings[ctx.plan.levels[s.level].rooms[s.room].uid]
			check(not under.has_point(s.below_rect.get_center()), "%s : plafond non percé sous le trou du toit" % label)
			var sky: bool = false
			for z: WetZone in ctx.wet_zones:
				sky = sky or (z.source == &"sky" and z.level == s.level and z.rect.encloses(s.below_rect))
			check(sky, "%s : pas de zone mouillée « sky » sous le trou du toit" % label)
			found["roof_open"] = found.get("roof_open", seed_)
		elif t == DamageArchetype.Target.WALL and s.data.get("from_floor", false):
			found["breach_floor"] = found.get("breach_floor", seed_)
	# Accessibilité : dans chaque pièce, les portes restent reliées malgré les trous du sol
	# (régions) pour un marcheur de 0,4 m de rayon.
	for fp: FloorPlan in ctx.plan.levels:
		for room: HousePlan.Room in fp.rooms:
			if room.type == HousePlan.RoomType.STAIRS or ctx.floors[room.uid].holes.is_empty():
				continue
			var area: PlacementArea = FurnitureFeature.make_area(ctx, fp, room)
			check(area.navigable(), "%s : pièce %d du niveau %d coupée par les dégâts" % [label, room.id, fp.index])
	# Toutes les pièces restent atteignables par les portes et l'escalier (le plan ne change pas).
	check(ctx.plan.reachable().size() == ctx.plan.room_count(), "%s : pièce inaccessible" % label)


# ---------------------------------------------------------------------------
# Maisons construites
# ---------------------------------------------------------------------------

func _house(tree: SceneTree, s: int) -> Array:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var house := ProceduralHouse.new()
	house.house_seed = s
	scene.add_child(house)
	Ground.make(scene, house.plan)
	await physics_frames(tree, 3)
	return [scene, house]


func _player(scene: Node3D) -> CharacterBody3D:
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	scene.add_child(player)
	return player


func _first(house: ProceduralHouse, pred: Callable) -> DamageSite:
	var data: DamageData = house.ctx.data(&"damage")
	for s: DamageSite in data.sites:
		if pred.call(s):
			return s
	return null


func _check_fall(tree: SceneTree, s: int) -> void:
	var made: Array = await _house(tree, s)
	var scene: Node3D = made[0]
	var house: ProceduralHouse = made[1]
	var site: DamageSite = _first(house, func(d: DamageSite) -> bool: return d.open and d.arch.target == DamageArchetype.Target.FLOOR)
	var fp: FloorPlan = house.plan.levels[site.level]
	var below: FloorPlan = house.plan.levels[site.level - 1]
	var c: Vector2 = site.rect.get_center()
	var player: CharacterBody3D = _player(scene)
	player.global_position = house.to_global(Vector3(c.x, fp.floor_y + 0.05, c.y))
	await physics_frames(tree, 150)
	var l: Vector3 = house.to_local(player.global_position)
	check(absf(l.y - below.floor_y) < 0.2, "graine %d : pas tombé dans le grand trou (y %.2f, sol du dessous %.2f)" % [s, l.y, below.floor_y])
	scene.queue_free()
	await tree.process_frame


func _check_blocked(tree: SceneTree, s: int) -> void:
	var made: Array = await _house(tree, s)
	var scene: Node3D = made[0]
	var house: ProceduralHouse = made[1]
	var site: DamageSite = _first(house, func(d: DamageSite) -> bool: return d.blocked)
	var fp: FloorPlan = house.plan.levels[site.level]
	var c: Vector2 = site.rect.get_center()
	var player: CharacterBody3D = _player(scene)
	# Départ à 1 m du bord, en marchant vers le centre du trou.
	var start := Vector3(c.x - site.rect.size.x * 0.5 - 1.0, fp.floor_y + 0.05, c.y)
	var room: Rect2 = fp.rooms[site.room].rect.grow(-0.45)
	start.x = clampf(start.x, room.position.x, room.end.x)
	player.global_position = house.to_global(start)
	var dir: Vector3 = house.to_global(Vector3(c.x, start.y, c.y)) - player.global_position
	player.rotation.y = atan2(-dir.x, -dir.z)
	await physics_frames(tree, 6)
	Input.action_press(&"move_forward")
	await physics_frames(tree, 240)
	Input.action_release(&"move_forward")
	await physics_frames(tree, 20)
	var l: Vector3 = house.to_local(player.global_position)
	check(absf(l.y - fp.floor_y) < 0.15, "graine %d : tombé ou monté dans un petit trou (y %.2f)" % [s, l.y])
	check(not site.rect.grow(-0.05).has_point(Vector2(l.x, l.z)), "graine %d : entré dans un petit trou" % s)
	scene.queue_free()
	await tree.process_frame


func _check_weak(tree: SceneTree, s: int) -> void:
	var made: Array = await _house(tree, s)
	var scene: Node3D = made[0]
	var house: ProceduralHouse = made[1]
	var site: DamageSite = _first(house, func(d: DamageSite) -> bool: return d.weak)
	var weak: WeakFloor = house.find_child("WeakFloor%d" % site.seed, true, false) as WeakFloor
	check(weak != null, "graine %d : plancher affaibli absent" % s)
	if weak == null:
		scene.queue_free()
		return
	# Navmesh : la zone affaiblie n'en fait pas partie.
	var island: NavIsland = house.make_nav_island(func(_p: Vector2) -> float: return 0.0)
	var nm: NavigationMesh = Ground.NavigationStep.bake_island(island)
	var fp: FloorPlan = house.plan.levels[site.level]
	check(not _navmesh_covers(nm, site.rect.get_center(), fp.floor_y), "graine %d : le navmesh passe sur le plancher affaibli" % s)
	var c: Vector2 = site.rect.get_center()
	var player: CharacterBody3D = _player(scene)
	player.global_position = house.to_global(Vector3(c.x, fp.floor_y + 0.05, c.y))
	await physics_frames(tree, 30)
	check(not weak.is_collapsed, "graine %d : plancher affaibli cédé trop vite" % s)
	var l0: Vector3 = house.to_local(player.global_position)
	check(absf(l0.y - fp.floor_y) < 0.15, "graine %d : le plancher affaibli ne porte pas (y %.2f)" % [s, l0.y])
	await physics_frames(tree, int(120 * (weak.collapse_time + 1.5)))
	check(weak.is_collapsed, "graine %d : plancher affaibli pas cédé (contrainte %.2f)" % [s, weak.stress])
	await physics_frames(tree, 120)
	var l: Vector3 = house.to_local(player.global_position)
	var below: FloorPlan = house.plan.levels[site.level - 1]
	check(absf(l.y - below.floor_y) < 0.35, "graine %d : pas tombé après la rupture (y %.2f, dessous %.2f)" % [s, l.y, below.floor_y])
	scene.queue_free()
	await tree.process_frame


## Un polygone du navmesh contient-il le point (x, z) près de la hauteur y ?
func _navmesh_covers(nm: NavigationMesh, p: Vector2, y: float) -> bool:
	var verts: PackedVector3Array = nm.get_vertices()
	for i: int in nm.get_polygon_count():
		var poly: PackedInt32Array = nm.get_polygon(i)
		var pts := PackedVector2Array()
		var ys: float = 0.0
		for k: int in poly:
			pts.append(Vector2(verts[k].x, verts[k].z))
			ys += verts[k].y
		if absf(ys / poly.size() - y) < 0.4 and Geometry2D.is_point_in_polygon(p, pts):
			return true
	return false


## Sous un trou du toit, la colonne verticale centrale ne croise aucun maillage entre le toit et
## le sol de la pièce (le champ de hauteur de la météo voit le trou ouvert).
func _check_rain(tree: SceneTree, s: int) -> void:
	var made: Array = await _house(tree, s)
	var scene: Node3D = made[0]
	var house: ProceduralHouse = made[1]
	var site: DamageSite = _first(house, func(d: DamageSite) -> bool: return d.arch.target == DamageArchetype.Target.ROOF and d.data.get("open", false) and d.level >= 0)
	var fp: FloorPlan = house.plan.levels[site.level]
	var r: Rect2 = site.below_rect
	var top_y: float = 50.0
	var blocked: Array[String] = []
	var samples: int = 0
	for i: int in 3:
		for j: int in 3:
			var p := Vector2(lerpf(r.position.x + r.size.x * 0.3, r.end.x - r.size.x * 0.3, i * 0.5), lerpf(r.position.y + r.size.y * 0.3, r.end.y - r.size.y * 0.3, j * 0.5))
			samples += 1
			for gi: Node in house.find_children("*", "GeometryInstance3D", true, false):
				var hit: String = _column_hit(gi as GeometryInstance3D, house, p, fp.floor_y + 0.05, top_y)
				if hit != "":
					blocked.append(hit)
					break
	# Le chevron laissé entier peut couper une colonne : au plus une sur neuf.
	check(blocked.size() <= 1, "graine %d : pluie bloquée sous le trou du toit par %s" % [s, blocked])
	print("graine %d : %d/%d colonnes de pluie libres sous le trou du toit" % [s, samples - blocked.size(), samples])
	scene.queue_free()
	await tree.process_frame


func _column_hit(gi: GeometryInstance3D, house: ProceduralHouse, p: Vector2, y0: float, y1: float) -> String:
	var mesh: Mesh = null
	if gi is MeshInstance3D:
		mesh = (gi as MeshInstance3D).mesh
	if mesh == null or not gi.is_visible_in_tree():
		return ""
	var xf: Transform3D = house.global_transform.affine_inverse() * gi.global_transform
	var a := Vector3(p.x, y0, p.y)
	var b := Vector3(p.x, y1, p.y)
	var faces: PackedVector3Array = mesh.get_faces()
	for k: int in range(0, faces.size(), 3):
		var v0: Vector3 = xf * faces[k]
		var v1: Vector3 = xf * faces[k + 1]
		var v2: Vector3 = xf * faces[k + 2]
		if Geometry3D.segment_intersects_triangle(a, b, v0, v1, v2) != null:
			return "%s (y %.2f)" % [gi.get_path(), (v0.y + v1.y + v2.y) / 3.0]
	return ""


func _check_perf(tree: SceneTree) -> void:
	var t_plan: float = 0.0
	var t_build: float = 0.0
	var t_detail: float = 0.0
	var n: int = 12
	for s: int in range(400, 400 + n):
		var house := ProceduralHouse.new()
		house.house_seed = s
		tree.root.add_child(house)
		t_plan += float(house.ctx.timings.get("damage/plan", 0.0))
		t_build += float(house.ctx.timings.get("damage/build", 0.0))
		t_detail += float(house.ctx.timings.get("damage/detail", 0.0))
		house.queue_free()
		await tree.process_frame
	print("perf dégâts par maison : plan %.2f ms, build %.2f ms, détail %.2f ms" % [t_plan / n, t_build / n, t_detail / n])
	check(t_plan / n < 20.0 and t_build / n < 25.0 and t_detail / n < 45.0, "dégâts trop lents")
