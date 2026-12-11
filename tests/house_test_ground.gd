extends RefCounted
## Pour les tests de maison : sol plat à y = 0 autour d'une maison posée à l'origine, percé sous
## son sous-sol exactement comme le terrain du monde (GroundHoles), navigation comme dans le monde
## (sol percé sous l'emprise, maison cuite en îlot, liens aux portes), et graines de test choisies
## par catégorie (sous-sol, étages).

const NavigationStep := preload("res://procgen/navigation/navigation_step.gd")


## Sol carré de 2 × half mètres, en triangles (cellules de 2 m) recoupés par les trous.
static func make(parent: Node3D, plan: HousePlan, half: float = 24.0) -> StaticBody3D:
	var holes := GroundHoles.new()
	for r: Rect2 in plan.ground_holes():
		holes.add_quad(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_faces(holes, half))
	var col := CollisionShape3D.new()
	col.shape = shape
	var body := StaticBody3D.new()
	body.name = "TestGround"
	body.set_meta(&"surface", &"mud")
	body.add_child(col)
	parent.add_child(body)
	return body


## Navigation de la scène, comme l'étape navigation du monde : région du sol percée sous
## l'emprise de la maison, région de la maison cuite en îlot, liens aux portes extérieures.
static func make_navigation(parent: Node3D, house: ProceduralHouse, half: float = 24.0) -> void:
	NavigationStep.setup_map(parent.get_world_3d().navigation_map)
	var island: NavIsland = house.make_nav_island(func(_p: Vector2) -> float: return 0.0)
	var holes := GroundHoles.new()
	for q: PackedVector2Array in island.holes:
		holes.add_quad(q)
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(_faces(holes, half), Transform3D.IDENTITY)
	var ground_nm: NavigationMesh = NavigationStep.new_navmesh()
	NavigationServer3D.bake_from_source_geometry_data(ground_nm, source)
	for nm: NavigationMesh in [ground_nm, NavigationStep.place_mesh(NavigationStep.bake_island(island), house.global_transform)]:
		var region := NavigationRegion3D.new()
		region.navigation_mesh = nm
		parent.add_child(region)
	for pair: PackedVector3Array in island.links:
		var link := NavigationLink3D.new()
		link.start_position = pair[0]
		link.end_position = pair[1]
		parent.add_child(link)


static func _faces(holes: GroundHoles, half: float) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var cell: float = 2.0
	var n: int = int(half * 2.0 / cell)
	for j: int in n:
		for i: int in n:
			var x0: float = -half + i * cell
			var z0: float = -half + j * cell
			var a := Vector3(x0, 0.0, z0)
			var b := Vector3(x0 + cell, 0.0, z0)
			var c := Vector3(x0, 0.0, z0 + cell)
			var d := Vector3(x0 + cell, 0.0, z0 + cell)
			holes.cut_triangle(a, b, c, faces)
			holes.cut_triangle(b, d, c, faces)
	return faces


## Premières graines (à partir de first) qui couvrent : plain-pied, sous-sol partiel, sous-sol
## total, un étage, deux étages avec sous-sol. count graines au plus.
static func pick_seeds(first: int, count: int) -> Array[int]:
	var wanted: Array[Callable] = [
		func(p: HousePlan) -> bool: return p.levels.size() == 1,
		func(p: HousePlan) -> bool: return p.basement == HousePlan.Basement.FULL and p.uppers == 2,
		func(p: HousePlan) -> bool: return p.basement == HousePlan.Basement.PARTIAL and p.uppers == 1,
		func(p: HousePlan) -> bool: return p.basement == HousePlan.Basement.NONE and p.uppers == 2,
		func(p: HousePlan) -> bool: return p.basement == HousePlan.Basement.FULL and p.uppers == 0,
		func(p: HousePlan) -> bool: return p.shape != HousePlan.Shape.RECT and p.uppers > 0 and p.top().footprint.size() == 1,
	]
	var out: Array[int] = []
	var s: int = first
	while not wanted.is_empty() and out.size() < count and s < first + 2000:
		var plan := HousePlan.new(s)
		for k: int in wanted.size():
			if wanted[k].call(plan):
				out.append(s)
				wanted.remove_at(k)
				break
		s += 1
	return out
