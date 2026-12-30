extends TestCase
## Mondes livrés (WorldLibrary, WorldMemo) : un monde posé à partir de ses données relues est
## identique, nœud par nœud, au monde calculé (transformations, collisions, navmesh, réglages, plans des
## maisons), et bien plus rapide ; fichier périmé ou abîmé ignoré ; tirage des graines dans la liste.

const SEED := 2
const DIR := "user://test_mondes"


func run(tree: SceneTree) -> void:
	_check_seeds()
	WorldLibrary.dir_override = ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(WorldLibrary.dir_override)
	var memo := WorldMemo.new()
	memo.recording = true
	var a: Array = await _generate(tree, memo)
	check(WorldLibrary.write(WorldLibrary.path_of(SEED), memo, WorldLibrary.fingerprint()) == OK, "écriture du monde impossible")
	print("fichier : %.2f Mo" % (FileAccess.get_size(WorldLibrary.path_of(SEED)) / 1048576.0))
	var t0: int = Time.get_ticks_msec()
	var again: WorldMemo = WorldLibrary.open(SEED)
	print("lecture : %d ms" % (Time.get_ticks_msec() - t0))
	check(again.data().size() == memo.data().size() and again.data().size() > 10, "données relues incomplètes")
	var b: Array = await _generate(tree, again)
	print("calculé %d ms, relu %d ms" % [a[1], b[1]])
	_compare(a[0], b[0])
	check(int(b[1]) * 2 < int(a[1]), "monde relu à peine plus rapide (%d ms contre %d ms)" % [b[1], a[1]])
	_check_stale()
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(WorldLibrary.dir_override.path_join(f))
	DirAccess.remove_absolute(WorldLibrary.dir_override)
	WorldLibrary.dir_override = ""


func _check_seeds() -> void:
	var seen: Dictionary = {}
	for s: int in WorldLibrary.SEEDS:
		seen[s] = true
	check(seen.size() == 50, "50 graines distinctes attendues, %d trouvées" % seen.size())
	var had: bool = FileAccess.file_exists(WorldLibrary.PLAYED_FILE)
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(WorldLibrary.PLAYED_FILE) if had else PackedByteArray()
	if had:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldLibrary.PLAYED_FILE))
	WorldLibrary.dir_override = "user://dossier_absent"
	var picked: Dictionary = {}
	var last: int = -1
	for k: int in 50:
		last = WorldLibrary.pick()
		picked[last] = true
	check(picked.size() == 50 and seen.has_all(picked.keys()), "un tour de tirage doit passer une fois par chaque monde")
	check(WorldLibrary.pick() != last, "nouveau tour : même monde deux fois de suite")
	WorldLibrary.dir_override = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldLibrary.PLAYED_FILE))
	if had:
		var f := FileAccess.open(WorldLibrary.PLAYED_FILE, FileAccess.WRITE)
		f.store_buffer(backup)


func _check_stale() -> void:
	var path: String = WorldLibrary.path_of(SEED)
	check(WorldLibrary.is_current(path, WorldLibrary.fingerprint()), "monde à jour jugé périmé")
	check(not WorldLibrary.is_current(path, "autre"), "empreinte différente acceptée")
	check(WorldLibrary.read(path, "autre").is_empty(), "données périmées relues")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("abîmé")
	f.close()
	check(WorldLibrary.open(SEED).data().is_empty(), "fichier abîmé relu")


## [signature (chemin -> description), durée en ms]
func _generate(tree: SceneTree, memo: WorldMemo) -> Array:
	var root := Node3D.new()
	tree.root.add_child(root)
	var t0: int = Time.get_ticks_msec()
	var ctx: GenContext = await GenPipeline.run(SEED, root, null, memo)
	var ms: int = Time.get_ticks_msec() - t0
	print("étapes ", ctx.timings)
	var sig: Dictionary = {}
	_describe(root, "", sig)
	sig["zones"] = var_to_str(WorldMemo.pack(ctx.underground_zones))
	for h: Node in root.find_children("House_*", "ProceduralHouse", true, false):
		var c: HouseContext = (h as ProceduralHouse).ctx
		var dp: DecorPlan = DecorFeature.plan_of(c)
		for part: Array in [["meubles", c.props], ["plateaux", c.surfaces], ["réservations", c.reservations.entries], ["décor", dp.items], ["decals", dp.decals], ["butin", c.data(LootSpotsFeature.KEY)]]:
			sig["%s/%s" % [h.name, part[0]]] = var_to_str(WorldMemo.pack(part[1]))
	root.queue_free()
	await tree.process_frame
	return [sig, ms]


func _describe(n: Node, path: String, sig: Dictionary) -> void:
	for i: int in n.get_child_count():
		var c: Node = n.get_child(i)
		var p: String = "%s/%d" % [path, i]
		# Groupes « _… » : internes au moteur, numérotés à chaque lancement.
		var d: Array = [c.get_class(), c.get_groups().filter(func(g: StringName) -> bool: return not String(g).begins_with("_"))]
		if c is Node3D:
			d.append((c as Node3D).transform)
		for m: StringName in c.get_meta_list():
			d.append([m, str(c.get_meta(m)) if not c.get_meta(m) is Object else ""])
		if c is CollisionShape3D:
			d.append(_shape((c as CollisionShape3D).shape))
		elif c is NavigationRegion3D:
			var nm: NavigationMesh = (c as NavigationRegion3D).navigation_mesh
			var polys: Array = []
			for k: int in nm.get_polygon_count():
				polys.append(nm.get_polygon(k))
			d.append([nm.get_vertices(), polys, nm.border_size, nm.cell_size])
		elif c is NavigationLink3D:
			d.append([(c as NavigationLink3D).start_position, (c as NavigationLink3D).end_position])
		elif c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			var mesh: Mesh = (c as MeshInstance3D).mesh
			d.append([mesh.get_surface_count(), mesh.get_aabb()])
		elif c is Decal:
			d.append([(c as Decal).size, (c as Decal).modulate])
		elif c is TerrainBody:
			d.append((c as TerrainBody).surface_grid)
		sig[p] = [c.name, hash(d)]
		_describe(c, p, sig)


func _shape(s: Shape3D) -> Array:
	if s is ConcavePolygonShape3D:
		return [(s as ConcavePolygonShape3D).get_faces()]
	if s is ConvexPolygonShape3D:
		return [(s as ConvexPolygonShape3D).points]
	if s is BoxShape3D:
		return [(s as BoxShape3D).size]
	if s is HeightMapShape3D:
		return [(s as HeightMapShape3D).map_data]
	return [s.get_class() if s != null else ""]


func _compare(a: Dictionary, b: Dictionary) -> void:
	check(a.size() == b.size(), "%d éléments calculés, %d relus" % [a.size(), b.size()])
	var shown: int = 0
	for k: Variant in a:
		var same: bool = b.has(k) and (a[k] == b[k] if a[k] is String else (a[k] as Array)[1] == (b[k] as Array)[1])
		if not same and shown < 8:
			shown += 1
			check(false, "différence en %s (%s)" % [k, str((a[k] as Array)[0]) if a[k] is Array else ""])
	print("%d éléments comparés" % a.size())
