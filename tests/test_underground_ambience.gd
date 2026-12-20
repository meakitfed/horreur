extends TestCase
## Ambiance du souterrain (procgen/underground/ambience/) : décor narratif posé (rien ne flotte,
## rien n'entre dans la terre, rien sur les chemins de marche), inscriptions et flaques sur une
## vraie surface, toiles accrochées, émetteurs de sons dans l'air ; registres cohérents (ids du
## catalogue, sons qui se chargent) ; déterminisme ; brume souterraine qui revient à l'origine.

const SEEDS: Array[int] = [1, 42]
const AMBIENCE_STEP := preload("res://procgen/underground/ambience/underground_ambience_step.gd")
## Tolérances (m) : maillage du champ au pas de 0,5 m.
const FLOAT_TOL := 0.14
const PATH_TOL := 0.45


func run(tree: SceneTree) -> void:
	_check_registries()
	_check_atmosphere()
	await _check_soundscape(tree)
	var first: String = ""
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var ctx: GenContext = await _gen(root, s)
		await physics_frames(tree, 3)
		var sig: String = _check_world(ctx, root, root.get_world_3d().direct_space_state, s)
		if s == SEEDS[0]:
			first = sig
		root.queue_free()
		await tree.process_frame
	# Déterminisme : même graine, même décor et mêmes sons.
	var again := Node3D.new()
	tree.root.add_child(again)
	await _gen(again, SEEDS[0])
	check(_signature(again) == first, "graine %d : ambiance différente d'une génération à l'autre" % SEEDS[0])
	again.queue_free()
	await tree.process_frame


func _gen(root: Node3D, s: int) -> GenContext:
	var ctx := GenContext.new(s)
	for script: Script in GenPipeline.STEPS:
		var step: GenStep = script.new()
		var out := Node3D.new()
		out.name = step.id().to_pascal_case()
		root.add_child(out)
		await step.run(ctx, out)
		if script == AMBIENCE_STEP:
			break
	return ctx


func _check_registries() -> void:
	var cat := AssetCatalog.load_default()
	var ids: Dictionary[StringName, bool] = {}
	for t: UndergroundDecorType in UndergroundDecorTypes.list():
		check(not ids.has(t.id), "décor souterrain : id %s en double" % t.id)
		ids[t.id] = true
		check(not t.chances.is_empty(), "décor %s : aucune zone" % t.id)
		if t.kind == UndergroundDecorType.Kind.PROP:
			for v: String in t.variants:
				check(cat.get_entry(StringName(v)) != null, "décor %s : %s absent du catalogue" % [t.id, v])
		elif t.kind == UndergroundDecorType.Kind.MARK:
			for v: String in t.variants:
				check(UndergroundDecorArt.MARKS.has(StringName(v)), "décor %s : motif %s inconnu" % [t.id, v])
		elif t.kind == UndergroundDecorType.Kind.STAIN:
			for v: String in t.variants:
				check(ResourceLoader.exists(v), "décor %s : image %s absente" % [t.id, v])
		if t.sound != &"":
			check(UndergroundSoundTypes.by_id(t.sound) != null, "décor %s : son %s inconnu" % [t.id, t.sound])
	for t: UndergroundSoundType in UndergroundSoundTypes.list():
		check(not t.streams.is_empty(), "son souterrain %s sans flux" % t.id)
		for p: String in t.streams:
			var st: AudioStream = UndergroundSoundSynth.stream(p)
			check(st != null and st.get_length() > 0.05, "son souterrain %s : %s ne se charge pas" % [t.id, p])
	for m: StringName in UndergroundDecorArt.MARKS:
		check(UndergroundDecorArt.mark_texture(m) != null, "motif %s non dessiné" % m)
	check(UndergroundDecorArt.web_material(0) != null and UndergroundDecorArt.puddle_texture() != null, "textures procédurales absentes")


## Brume : sous terre, plus de bleu ; dehors, valeurs d'origine rendues, même si la météo réécrit.
func _check_atmosphere() -> void:
	var env := Environment.new()
	var blue := Color(0.4, 0.45, 0.52)
	env.volumetric_fog_albedo = blue
	env.volumetric_fog_density = 0.07
	var a := UndergroundAtmosphere.new()
	a.apply(env, 1.0)
	check(env.volumetric_fog_albedo.is_equal_approx(UndergroundAtmosphere.FOG_ALBEDO), "brume souterraine encore bleue")
	check(env.volumetric_fog_albedo.b <= env.volumetric_fog_albedo.r, "brume souterraine plus bleue que rouge")
	# La météo réécrit sa valeur : elle devient la nouvelle origine.
	env.volumetric_fog_density = 0.1
	a.apply(env, 1.0)
	check(is_equal_approx(env.volumetric_fog_density, UndergroundAtmosphere.FOG_DENSITY), "densité souterraine non appliquée après la météo")
	a.apply(env, 0.0)
	check(env.volumetric_fog_albedo.is_equal_approx(blue), "brume extérieure non rendue en sortant")
	check(is_equal_approx(env.volumetric_fog_density, 0.1), "densité extérieure non rendue en sortant")
	a.free()


## Paysage sonore : un son ponctuel à portée finit par être lu.
func _check_soundscape(tree: SceneTree) -> void:
	var holder := Node3D.new()
	tree.root.add_child(holder)
	var sc := UndergroundSoundscape.new()
	holder.add_child(sc)
	var t: UndergroundSoundType = UndergroundSoundTypes.by_id(&"goutte")
	var p: AudioStreamPlayer3D = UndergroundSoundscape.make_player(t)
	holder.add_child(p)
	sc.add(p, t)
	for i: int in 4:
		sc.tick(Vector3(0, 0, 1), t.interval.y + 1.0)
	check(p.stream != null, "paysage sonore : la goutte à portée n'a jamais été jouée")
	holder.queue_free()
	await tree.process_frame


func _ambience_nodes(root: Node3D, group: StringName) -> Array[Node]:
	var out: Array[Node] = []
	for n: Node in root.find_children("*", "", true, false):
		if n.is_in_group(group):
			out.append(n)
	return out


func _signature(root: Node3D) -> String:
	var parts := PackedStringArray()
	for n: Node in _ambience_nodes(root, UndergroundDecorPlacer.GROUP):
		var p: Vector3 = (n as Node3D).global_position
		parts.append("%s@%.2f,%.2f,%.2f" % [n.get_meta(&"decor_type"), p.x, p.y, p.z])
	for n: Node in _ambience_nodes(root, UndergroundSoundscape.GROUP):
		var p: Vector3 = n.get_meta(&"world_point")
		parts.append("%s@%.2f,%.2f,%.2f" % [n.get_meta(&"sound_type"), p.x, p.y, p.z])
	return "|".join(parts)


func _check_world(ctx: GenContext, root: Node3D, space: PhysicsDirectSpaceState3D, s: int) -> String:
	var fields: Array[UndergroundField] = []
	var inv: Array[Transform3D] = []
	var paths: Array[PackedVector3Array] = []
	for n: UndergroundNetwork in ctx.underground:
		var f := UndergroundField.new(n)
		fields.append(f)
		inv.append(n.transform().affine_inverse())
		paths.append(_walk_paths(n, f))
	var bad := PackedStringArray()
	var props: int = 0
	var decor: Array[Node] = _ambience_nodes(root, UndergroundDecorPlacer.GROUP)
	for node: Node in decor:
		var net_id: int = _net_of(node)
		var f: UndergroundField = fields[net_id]
		var tf: Transform3D = inv[net_id]
		var kind: StringName = node.get_meta(&"decor_type")
		if node.has_meta(&"decor_base"):
			props += 1
			var base: Vector3 = node.get_meta(&"decor_base")
			var up: Vector3 = node.get_meta(&"decor_up")
			var r: float = node.get_meta(&"decor_radius")
			var h: float = node.get_meta(&"decor_height")
			var ray := PhysicsRayQueryParameters3D.create(base + up * 0.3, base - up * 0.5)
			var hit: Dictionary = space.intersect_ray(ray)
			if hit.is_empty():
				bad.append("%s flotte (pas de sol sous %s)" % [kind, base])
			elif (hit["position"] as Vector3).distance_to(base) > FLOAT_TOL:
				bad.append("%s à %.2f m du sol en %s" % [kind, (hit["position"] as Vector3).distance_to(base), base])
			if f.value(tf * (base + up * maxf(h * 0.9, 0.12))) >= 0.0:
				bad.append("%s dans la terre en %s" % [kind, base])
			var m: float = _path_dist(tf * base, paths[net_id])
			if m < r + PATH_TOL:
				bad.append("%s sur un chemin (%.2f m) en %s" % [kind, m, base])
		elif node.has_meta(&"mark_point"):
			var p: Vector3 = node.get_meta(&"mark_point")
			var nrm: Vector3 = node.get_meta(&"mark_normal")
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(p + nrm * 0.3, p - nrm * 0.35)).is_empty():
				bad.append("%s sans paroi en %s" % [kind, p])
		elif node.has_meta(&"puddle_point"):
			var p: Vector3 = node.get_meta(&"puddle_point")
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 0.3))
			if hit.is_empty() or absf((hit["position"] as Vector3).y - p.y) > FLOAT_TOL:
				bad.append("flaque sans sol en %s" % p)
		elif node.has_meta(&"web_corners"):
			var q: PackedVector3Array = node.get_meta(&"web_corners")
			for c: Vector3 in q:
				if f.value(tf * c) < -0.18:
					bad.append("toile qui flotte en %s" % c)
					break
	var sounds: Array[Node] = _ambience_nodes(root, UndergroundSoundscape.GROUP)
	var kinds: Dictionary[StringName, int] = {}
	for node: Node in sounds:
		var p: Vector3 = node.get_meta(&"world_point")
		var net_id: int = _net_of(node)
		kinds[node.get_meta(&"sound_type")] = kinds.get(node.get_meta(&"sound_type"), 0) + 1
		if fields[net_id].value(inv[net_id] * p) >= 0.0:
			bad.append("son %s dans la terre en %s" % [node.get_meta(&"sound_type"), p])
	# Le décor laisse libres les luminaires et commandes de l'éclairage (ctx.underground_reserved).
	check(not ctx.underground_reserved.is_empty(), "graine %d : aucun emplacement réservé par l'éclairage" % s)
	for node: Node in decor:
		if not node.has_meta(&"decor_base"):
			continue
		var b: Vector3 = node.get_meta(&"decor_base")
		var rr: float = node.get_meta(&"decor_radius")
		for q: Vector4 in ctx.underground_reserved:
			if Vector3(q.x, q.y, q.z).distance_to(b) < rr + q.w:
				bad.append("%s sur un emplacement de l'éclairage en %s" % [node.get_meta(&"decor_type"), b])
	check(props >= ctx.underground.size() * 3, "graine %d : trop peu d'objets dans le souterrain (%d)" % [s, props])
	check(sounds.size() >= ctx.underground.size() * 3, "graine %d : trop peu de sons (%d)" % [s, sounds.size()])
	check(bad.is_empty(), "graine %d : %d défauts de décor, ex. %s" % [s, bad.size(), " ; ".join(bad.slice(0, 6))])
	print("graine %d : %d décors (%d objets), %d sons %s, %d poches de poussière" % [s, decor.size(), props, sounds.size(), kinds, _ambience_nodes(root, &"underground_dust").size()])
	return _signature(root)


## Réseau d'un nœud d'ambiance (racine « Network_<id> »).
func _net_of(n: Node) -> int:
	var p: Node = n
	while p != null:
		if String(p.name).begins_with("Network_"):
			return int(String(p.name).substr(8))
		p = p.get_parent()
	return 0


## Chemins de marche (repère du réseau) : passage de chaque case vers celui de ses voisines.
func _walk_paths(n: UndergroundNetwork, f: UndergroundField) -> PackedVector3Array:
	var out := PackedVector3Array()
	for at: Vector2i in n.cells:
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		if not UndergroundField.meshed(c):
			continue
		var a: Vector3 = _walk(n, f, c)
		for s: int in 4:
			if c.mask & (1 << s) == 0:
				continue
			var nb: UndergroundNetwork.Cell = n.get_cell(at + UndergroundNetwork.DIRS[s])
			if nb == null or not UndergroundField.meshed(nb):
				continue
			out.append(a)
			out.append(_walk(n, f, nb))
	return out


func _walk(n: UndergroundNetwork, f: UndergroundField, c: UndergroundNetwork.Cell) -> Vector3:
	var q: Vector2 = f.walk_point(c)
	var cc: Vector2 = n.cell_center(c.at)
	return Vector3(cc.x + q.x, f.floor_at(c, q), cc.y + q.y)


func _path_dist(p: Vector3, segs: PackedVector3Array) -> float:
	var best: float = INF
	var p2 := Vector2(p.x, p.z)
	for k: int in range(0, segs.size(), 2):
		var a: Vector3 = segs[k]
		var b: Vector3 = segs[k + 1]
		if absf(p.y - (a.y + b.y) * 0.5) > 2.5:
			continue
		best = minf(best, Geometry2D.get_closest_point_to_segment(p2, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p2))
	return best
