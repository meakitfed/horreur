class_name NavMemo
extends RefCounted
## Navmesh de l'étape navigation, notés et relus (WorldMemo) : une fois cuits, ce ne sont que des
## sommets et des polygones. Relus, ni collisions à parcourir ni cuisson.

const KEY := "navigation"


static func save(ctx: GenContext, out: Node3D) -> void:
	if not ctx.memo.recording:
		return
	var rows: Array[Array] = []
	for child: Node in out.get_children():
		var region: NavigationRegion3D = child as NavigationRegion3D
		if region == null:
			continue
		var nm: NavigationMesh = region.navigation_mesh
		# Polygones à la suite : nombre de sommets, puis indices.
		var polys := PackedInt32Array()
		for k: int in nm.get_polygon_count():
			var poly: PackedInt32Array = nm.get_polygon(k)
			polys.append(poly.size())
			polys.append_array(poly)
		rows.append([String(region.name), nm.border_size, nm.get_vertices(), polys])
	ctx.memo.put(KEY, rows)


## Pose les régions et les liens relus. Faux si rien n'est noté pour ce monde.
static func restore(ctx: GenContext, out: Node3D) -> bool:
	if not ctx.memo.has(KEY):
		return false
	var step: GDScript = load("res://procgen/navigation/navigation_step.gd")
	var template: NavigationMesh = step.call(&"new_navmesh")
	for island: NavIsland in ctx.nav_islands:
		add_links(island, out)
	for row: Array in ctx.memo.fetch(KEY):
		var nm: NavigationMesh = template.duplicate()
		nm.border_size = row[1]
		nm.set_vertices(row[2])
		var polys: PackedInt32Array = row[3]
		var at: int = 0
		while at < polys.size():
			var n: int = polys[at]
			nm.add_polygon(polys.slice(at + 1, at + 1 + n))
			at += n + 1
		var region := NavigationRegion3D.new()
		region.name = row[0]
		region.navigation_mesh = nm
		out.add_child(region)
	return true


## Liens d'un îlot (maison, mine) vers le terrain.
static func add_links(island: NavIsland, out: Node3D) -> void:
	for pair: PackedVector3Array in island.links:
		var link := NavigationLink3D.new()
		link.start_position = pair[0]
		link.end_position = pair[1]
		out.add_child(link)
