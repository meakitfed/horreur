extends TestCase
## Perf des maisons sur un monde complet (graine 1, génération étalée comme en jeu) : pire image
## pendant l'étape houses, nœuds, instances de géométrie et draw calls estimés (surfaces visibles,
## en tenant compte des distances de visibilité) depuis le point d'apparition, avant et après le
## streaming du détail. Référence avant l'architecture par features (même graine) : 5576 nœuds,
## 1264 instances, 1617 surfaces (573 à portée de l'apparition), 449 decals.

const MAX_DRAWS_EYE := 600
const MAX_GEOM := 600


func run(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var step: Array[String] = [""]
	var worst: Dictionary = {}
	var last: Array[int] = [Time.get_ticks_usec()]
	root.child_entered_tree.connect(func(n: Node) -> void: step[0] = n.name)
	var cb: Callable = func() -> void:
		var now: int = Time.get_ticks_usec()
		worst[step[0]] = maxf(float(worst.get(step[0], 0.0)), (now - last[0]) / 1000.0)
		last[0] = now
	tree.process_frame.connect(cb)
	var ctx: GenContext = await GenPipeline.run(1, root, tree)
	tree.process_frame.disconnect(cb)
	var houses: Node = root.get_node("Houses")
	var eye: Vector3 = ctx.spawn.origin + Vector3.UP * 1.6
	var before: Dictionary = _count(houses, eye)
	print("étape houses : %.0f ms, pire image %.1f ms ; %s" % [ctx.timings["houses"], worst.get("Houses", 0.0), before])
	var streamer: HouseStreamer = houses.get_node_or_null("Streamer") as HouseStreamer
	check(streamer != null and streamer.houses.size() == ctx.all_lots().size(), "maisons non confiées au streamer")
	if streamer == null:
		root.queue_free()
		return
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = eye
	cam.current = true
	var near: int = 0
	for h: ProceduralHouse in streamer.houses:
		if HouseStreamer.edge_distance(h, eye) < streamer.load_distance:
			near += 1
	await wait_real(tree, func() -> bool: return streamer.loads >= near and not streamer.is_busy(), 30.0)
	var after: Dictionary = _count(houses, eye)
	var loaded: int = 0
	for h: ProceduralHouse in streamer.houses:
		loaded += 1 if h.detail_loaded else 0
	print("après streaming (%d maison(s) à portée, %d chargée(s)) : %s" % [near, loaded, after])
	check(loaded == near, "%d maisons chargées pour %d à portée" % [loaded, near])
	check(int(after["draws_eye"]) <= MAX_DRAWS_EYE, "trop de draw calls à l'apparition : %d" % after["draws_eye"])
	check(int(after["geom"]) <= MAX_GEOM, "trop d'instances de géométrie : %d" % after["geom"])
	# Mesure de l'image pendant un chargement : la pire image d'un chargement de détail.
	var w: float = 0.0
	cam.global_position = eye + Vector3(0.0, 500.0, 0.0)
	await physics_frames(tree, 30)
	cam.global_position = eye
	var t_end: int = Time.get_ticks_msec() + 20000
	var prev: int = Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end:
		await tree.process_frame
		var now: int = Time.get_ticks_usec()
		w = maxf(w, (now - prev) / 1000.0)
		prev = now
		if streamer.loads >= near * 2 and not streamer.is_busy():
			break
	print("pire image pendant le rechargement du détail : %.1f ms" % w)
	root.queue_free()
	await tree.process_frame


func _count(root: Node, eye: Vector3) -> Dictionary:
	var nodes: int = 0
	var geom: int = 0
	var draws_all: int = 0
	var draws_eye: int = 0
	var decals: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		nodes += 1
		stack.append_array(n.get_children())
		if n is Decal:
			decals += 1
		if not n is GeometryInstance3D or not (n as Node3D).is_visible_in_tree():
			continue
		var gi: GeometryInstance3D = n
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		if mesh == null:
			continue
		geom += 1
		draws_all += mesh.get_surface_count()
		if gi.visibility_range_end <= 0.0 or gi.global_position.distance_to(eye) <= gi.visibility_range_end:
			draws_eye += mesh.get_surface_count()
	return {"nodes": nodes, "geom": geom, "draws_all": draws_all, "draws_eye": draws_eye, "decals": decals}
