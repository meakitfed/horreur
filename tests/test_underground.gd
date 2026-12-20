extends TestCase
## Souterrains : même graine -> même réseau ; galeries toutes reliées (aucun module isolé, aucune
## porte dans le vide, hauteurs raccordées) ; chaque cave reliée l'est vraiment (trou dans le sol
## de la cave, escalier dessous, passage jusqu'à une galerie) ; collisions continues (rayons depuis
## l'intérieur de chaque case : rien ne s'échappe) ; un joueur (capsule) va d'une entrée à une
## autre ; navigation de l'îlot ; temps de génération. Marche avec et sans l'asset Old Mine.

const SEEDS: Array[int] = [1, 2, 3, 7, 42, 99]
## Graines construites physiquement (rayons, marche, maisons, navigation) : avec le kit du projet
## (asset Old Mine s'il est importé), puis avec un kit vide (modules provisoires seuls).
const BUILT: Array[int] = [1, 42]
const PROVISIONAL: Array[int] = [42]
const NAV_STEP := preload("res://procgen/navigation/navigation_step.gd")
const UNDERGROUND_STEP := preload("res://procgen/underground/underground_step.gd")
## Capsule du joueur (player.tscn) et marge au-dessus du sol pendant la marche.
const CAPSULE_R := 0.32
const CAPSULE_H := 1.75
const WALK_LIFT := 0.12
const WALK_STEP := 0.5
## Montée maximale entre deux pas (m).
const MAX_STEP_UP := 0.35
## Portée des rayons d'étanchéité (m).
const LEAK_RANGE := 9.0

var _networks: int = 0
var _links: int = 0
var _entrances: int = 0


func run(tree: SceneTree) -> void:
	var plan_ms: float = 0.0
	var step_ms: float = 0.0
	for s: int in SEEDS:
		var a: Array = await _plan(tree, s)
		var b: Array = await _plan(tree, s)
		check(a[1] == b[1], "graine %d : deux réseaux différents pour la même graine" % s)
		step_ms += float(a[2])
		var t0: int = Time.get_ticks_usec()
		var again: Array[UndergroundNetwork] = UndergroundPlanner.new(a[4] as GenContext, UNDERGROUND_STEP.TUNING).plan()
		plan_ms += (Time.get_ticks_usec() - t0) / 1000.0
		check(again.size() == (a[0] as Array).size(), "graine %d : le plan refait ne donne pas le même nombre de réseaux" % s)
		var nets: Array[UndergroundNetwork] = a[0]
		for n: UndergroundNetwork in nets:
			_check_graph(n, s)
			_networks += 1
			_links += n.links.size()
			_entrances += n.entrances.size()
		(a[3] as Node).queue_free()
		(b[3] as Node).queue_free()
		await tree.process_frame
	print("souterrains : %d réseaux, %d entrées, %d caves reliées sur %d graines ; étape moyenne %.1f ms dont plan %.1f ms" % [_networks, _entrances, _links, SEEDS.size(), step_ms / SEEDS.size(), plan_ms / SEEDS.size()])
	check(_networks > 0, "aucun réseau souterrain sur les graines testées")
	check(_links > 0, "aucune cave reliée sur les graines testées")
	for s: int in BUILT:
		await _built(tree, s, false)
	for s: int in PROVISIONAL:
		await _built(tree, s, true)


## Étapes jusqu'aux souterrains compris. Renvoie [réseaux, signature, ms du plan, racine, ctx].
func _plan(tree: SceneTree, s: int) -> Array:
	var root := Node3D.new()
	tree.root.add_child(root)
	var ctx := GenContext.new(s)
	var ms: float = 0.0
	for script: Script in GenPipeline.STEPS:
		var step: GenStep = script.new()
		var out := Node3D.new()
		out.name = step.id().to_pascal_case()
		root.add_child(out)
		var t0: int = Time.get_ticks_usec()
		await step.run(ctx, out)
		if script == UNDERGROUND_STEP:
			ms = (Time.get_ticks_usec() - t0) / 1000.0
			break
	var sig: PackedStringArray = []
	for n: UndergroundNetwork in ctx.underground:
		sig.append(n.signature())
	return [ctx.underground, "\n".join(sig), ms, root, ctx]


## Graphe : chaque côté ouvert mène à une case qui s'ouvre en retour, à la même hauteur ;
## sauf la sortie d'une tranchée et le haut d'un escalier de cave. Tout est relié à la 1re case.
func _check_graph(n: UndergroundNetwork, s: int) -> void:
	var tag: String = "graine %d réseau %d" % [s, n.id]
	check(not n.entrances.is_empty() or not n.links.is_empty(), "%s : ni entrée ni cave reliée" % tag)
	var keys: Array[Vector2i] = UndergroundLayout.sorted_keys(n)
	for at: Vector2i in keys:
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		check(c.module != &"", "%s : case %s sans module (masque %d)" % [tag, at, c.mask])
		for side: int in 4:
			if c.mask & (1 << side) == 0:
				continue
			var nb: UndergroundNetwork.Cell = n.get_cell(at + UndergroundNetwork.DIRS[side])
			if nb == null:
				check(_allowed_void(n, c, side), "%s : case %s ouverte sur le vide (côté %d)" % [tag, at, side])
				continue
			check(nb.mask & (1 << ((side + 2) % 4)) != 0, "%s : passage à sens unique %s -> %s" % [tag, at, nb.at])
			var h0: float = n.side_floor(c, side)
			var h1: float = n.side_floor(nb, (side + 2) % 4)
			check(absf(h0 - h1) < 0.01, "%s : marche de %.2f m entre %s et %s" % [tag, absf(h0 - h1), at, nb.at])
	var seen: Dictionary[Vector2i, bool] = {keys[0]: true}
	var queue: Array[Vector2i] = [keys[0]]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		for side: int in 4:
			var b: Vector2i = at + UndergroundNetwork.DIRS[side]
			if c.mask & (1 << side) != 0 and n.has(b) and not seen.has(b):
				seen[b] = true
				queue.append(b)
	check(seen.size() == keys.size(), "%s : %d module(s) isolé(s) sur %d" % [tag, keys.size() - seen.size(), keys.size()])
	for l: UndergroundNetwork.Link in n.links:
		var j: UndergroundNetwork.Cell = n.get_cell(l.joins)
		check(j != null and j.role == UndergroundNetwork.Role.GALLERY, "%s : la cave %d n'aboutit pas à une galerie" % [tag, l.house_seed])


func _allowed_void(n: UndergroundNetwork, c: UndergroundNetwork.Cell, side: int) -> bool:
	for e: UndergroundNetwork.Entrance in n.entrances:
		if e.cell == c.at and e.side == side:
			return true
	return false


## Monde construit (jusqu'aux souterrains) + maisons reliées : collisions, caves, marche, navigation.
func _built(tree: SceneTree, s: int, provisional: bool) -> void:
	var r: Array = await _plan(tree, s)
	var ctx: GenContext = r[4]
	var root: Node3D = r[3]
	if provisional:
		_rebuild_provisional(ctx, root)
	var t0: int = Time.get_ticks_usec()
	var houses: Array[ProceduralHouse] = await _linked_houses(ctx, root)
	var house_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	await physics_frames(tree, 3)
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	for n: UndergroundNetwork in ctx.underground:
		_check_seal(n, space, s)
		_check_walk(n, space, s)
	for h: ProceduralHouse in houses:
		_check_cellar(ctx, h, space, s)
	if not ctx.underground.is_empty():
		await _check_nav(tree, ctx, root, s, houses.size(), house_ms)
	root.queue_free()
	await tree.process_frame


## Navigation du réseau 0 : îlot cuit comme en jeu, posé sur la carte du monde ; un chemin
## mène de la première entrée (ou trappe) à chaque case.
func _check_nav(tree: SceneTree, ctx: GenContext, root: Node3D, s: int, n_houses: int, house_ms: float) -> void:
	var t1: int = Time.get_ticks_usec()
	var island: NavIsland = ctx.nav_islands[0]
	var nm: NavigationMesh = NAV_STEP.bake_island(island)
	var nav_ms: float = (Time.get_ticks_usec() - t1) / 1000.0
	var map: RID = root.get_world_3d().navigation_map
	NAV_STEP.setup_map(map)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = NAV_STEP.place_mesh(nm, island.root.global_transform)
	root.add_child(region)
	# Départ : dans la galerie (bouche d'une entrée à pied, sinon pied d'un escalier de cave).
	var n0: UndergroundNetwork = ctx.underground[0]
	var start: Vector3 = n0.links[0].bottom if not n0.links.is_empty() else island.links[0][0]
	for e: UndergroundNetwork.Entrance in n0.entrances:
		if e.kind != UndergroundEntranceType.Kind.SHAFT:
			start = e.inside
			break
	var ready: bool = await wait_real(tree, func() -> bool:
		return NavigationServer3D.map_get_closest_point_owner(map, start) == region.get_rid(), 20.0)
	check(ready, "graine %d : carte de navigation du réseau 0 pas prête" % s)
	var reached: int = 0
	var bad: PackedStringArray = []
	for pr: PackedVector3Array in island.probes:
		var ok: bool = false
		for p: Vector3 in pr:
			var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, p, true)
			if not path.is_empty() and path[path.size() - 1].distance_to(p) < 0.6:
				ok = true
				break
		if ok:
			reached += 1
		elif bad.size() < 4:
			bad.append(str(ctx.underground[0].cell_at_world(Vector2(pr[0].x, pr[0].z)).at))
	print("graine %d : navigation du réseau 0 : %d/%d cases atteintes (cuisson %.0f ms) ; %d maisons reliées construites (%.0f ms)" % [s, reached, island.probes.size(), nav_ms, n_houses, house_ms])
	check(reached == island.probes.size(), "graine %d : navigation du réseau 0, %d/%d cases atteintes (ex. %s)" % [s, reached, island.probes.size(), ", ".join(bad)])


## Reconstruit les réseaux avec un kit vide (comme la release, sans l'asset).
func _rebuild_provisional(ctx: GenContext, root: Node3D) -> void:
	var out: Node3D = root.get_node("Underground") as Node3D
	for child: Node in out.get_children():
		out.remove_child(child)
		child.free()
	ctx.nav_islands.clear()
	for n: UndergroundNetwork in ctx.underground:
		var b := UndergroundBuilder.new(n, UNDERGROUND_STEP.TUNING, UndergroundKit.new())
		check(not b.real, "kit vide : rendu provisoire attendu")
		var net_root: Node3D = b.build(out)
		ctx.nav_islands.append(b.nav_island(net_root, b.trench_holes()))


func _linked_houses(ctx: GenContext, root: Node3D) -> Array[ProceduralHouse]:
	var out: Array[ProceduralHouse] = []
	for lot: Lot in ctx.all_lots():
		if not ctx.mine_hatches.has(lot.house_seed):
			continue
		var house := ProceduralHouse.new()
		house.house_seed = lot.house_seed
		house.max_basement_depth = ProceduralHouse.basement_depth_for(lot.height, ctx.water_level)
		house.mine_hatch = ctx.mine_hatches[lot.house_seed]
		house.furnish = false
		house.build_on_ready = false
		house.position = Vector3(lot.center.x, lot.height, lot.center.y)
		house.rotation.y = lot.yaw
		root.add_child(house)
		await house.rebuild_async(Callable())
		out.append(house)
	return out


## Étanchéité : depuis l'intérieur de chaque case couverte, des rayons dans toutes les directions
## touchent une paroi avant LEAK_RANGE ; vers chaque côté fermé, le mur est à la demi-largeur.
func _check_seal(n: UndergroundNetwork, space: PhysicsDirectSpaceState3D, s: int) -> void:
	var leaks: int = 0
	var first: String = ""
	var dirs: Array[Vector3] = []
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				if x != 0 or y != 0 or z != 0:
					dirs.append(Vector3(x, y, z).normalized())
	for at: Vector2i in UndergroundLayout.sorted_keys(n):
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		if c.role != UndergroundNetwork.Role.GALLERY or _near_trench(n, at):
			continue
		var o: Vector3 = _world(n, at, c.floor_y + 1.0)
		for d: Vector3 in dirs:
			var hit: Dictionary = _ray(space, o, o + d * LEAK_RANGE)
			if hit.is_empty() and not _through_trench(n, o, d) and not _inside(n, o + d * LEAK_RANGE):
				leaks += 1
				if first.is_empty():
					first = "case %s (%s) direction %s" % [at, c.module, d]
	check(leaks == 0, "graine %d réseau %d : %d rayon(s) sortent des galeries, ex. %s" % [s, n.id, leaks, first])


## Le rayon passe-t-il au-dessus d'une tranchée (sortie à ciel ouvert, terrain non construit ici) ?
func _through_trench(n: UndergroundNetwork, o: Vector3, d: Vector3) -> bool:
	var t: float = 0.0
	while t < LEAK_RANGE:
		var p: Vector3 = o + d * t
		var c: UndergroundNetwork.Cell = n.cell_at_world(Vector2(p.x, p.z))
		if c != null and c.role == UndergroundNetwork.Role.TRENCH:
			return true
		t += WALK_STEP
	return false


## Le point est-il encore dans une galerie (rayon long dans l'axe d'un couloir) ?
func _inside(n: UndergroundNetwork, p: Vector3) -> bool:
	var c: UndergroundNetwork.Cell = n.cell_at_world(Vector2(p.x, p.z))
	if c == null:
		return false
	var y: float = UndergroundShapes.new(n).floor_at(c, n.to_local(Vector2(p.x, p.z)) - n.cell_center(c.at))
	return p.y > y - 0.05 and p.y < y + UndergroundShapes.ENV_H


## Case voisine d'une tranchée (à ciel ouvert : les rayons y sortent normalement) ?
func _near_trench(n: UndergroundNetwork, at: Vector2i) -> bool:
	for d: Vector2i in UndergroundNetwork.DIRS:
		var c: UndergroundNetwork.Cell = n.get_cell(at + d)
		if c != null and c.role == UndergroundNetwork.Role.TRENCH:
			return true
	return false


## Marche d'une capsule de joueur : entre deux entrées, et depuis le pied de chaque escalier de
## cave jusqu'à une entrée (ou une autre cave) : sol sous chaque pas, marches franchissables,
## rien ne bloque.
func _check_walk(n: UndergroundNetwork, space: PhysicsDirectSpaceState3D, s: int) -> void:
	var ends: Array[Vector2i] = []
	for e: UndergroundNetwork.Entrance in n.entrances:
		ends.append(e.cell)
	for l: UndergroundNetwork.Link in n.links:
		ends.append(l.joins)
	if ends.size() < 2:
		return
	_walk(n, space, s, ends[0], ends[1])
	for k: int in range(n.entrances.size(), ends.size()):
		_walk(n, space, s, ends[k], ends[0] if k != 0 else ends[1])


func _walk(n: UndergroundNetwork, space: PhysicsDirectSpaceState3D, s: int, from: Vector2i, to: Vector2i) -> void:
	var path: Array[Vector2i] = _cell_path(n, from, to)
	check(not path.is_empty(), "graine %d réseau %d : pas de chemin entre %s et %s" % [s, n.id, from, to])
	if path.is_empty():
		return
	var field := UndergroundField.new(n)
	var pts: Array[Vector2] = []
	for i: int in path.size():
		var cell: UndergroundNetwork.Cell = n.get_cell(path[i])
		if i > 0:
			# Bord commun, à côté de la voie ferrée s'il y en a une.
			var side: Vector2 = UndergroundField.beside_rails(cell)
			if side == Vector2.ZERO:
				side = UndergroundField.beside_rails(n.get_cell(path[i - 1]))
			pts.append((n.cell_center(path[i - 1]) + n.cell_center(path[i])) * 0.5 + side)
		pts.append(n.cell_center(path[i]) + field.walk_point(cell))
	var capsule := CapsuleShape3D.new()
	capsule.radius = CAPSULE_R
	capsule.height = CAPSULE_H
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	var prev_y: float = NAN
	var prev: Vector3 = Vector3.ZERO
	for k: int in pts.size() - 1:
		var steps: int = maxi(1, ceili(pts[k].distance_to(pts[k + 1]) / WALK_STEP))
		for j: int in steps + 1:
			var p: Vector2 = pts[k].lerp(pts[k + 1], j / float(steps))
			var w: Vector2 = n.to_world(p)
			var hit: Dictionary = _ray(space, Vector3(w.x, n.y_ref + 30.0, w.y), Vector3(w.x, n.y_ref - 30.0, w.y), true, n, p)
			if hit.is_empty():
				check(false, "graine %d réseau %d : pas de sol en %s" % [s, n.id, p])
				return
			var y: float = (hit["position"] as Vector3).y
			if not is_nan(prev_y) and y - prev_y > MAX_STEP_UP:
				check(false, "graine %d réseau %d : marche de %.2f m en %s" % [s, n.id, y - prev_y, p])
				return
			var here := Vector3(w.x, y + WALK_LIFT + CAPSULE_H * 0.5, w.y)
			if not is_nan(prev_y):
				q.transform = Transform3D(Basis.IDENTITY, prev)
				q.motion = here - prev
				var frac: PackedFloat32Array = space.cast_motion(q)
				if frac.size() > 0 and frac[0] < 1.0:
					check(false, "graine %d réseau %d : la capsule bute en %s (%.2f)" % [s, n.id, p, frac[0]])
					return
			prev = here
			prev_y = y


func _cell_path(n: UndergroundNetwork, a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var prev: Dictionary[Vector2i, Vector2i] = {a: a}
	var queue: Array[Vector2i] = [a]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_front()
		if at == b:
			var out: Array[Vector2i] = [b]
			while out[0] != a:
				out.insert(0, prev[out[0]])
			return out
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		for side: int in 4:
			var nb: Vector2i = at + UndergroundNetwork.DIRS[side]
			if c.mask & (1 << side) != 0 and n.has(nb) and not prev.has(nb) and n.get_cell(nb).role != UndergroundNetwork.Role.LINK:
				prev[nb] = at
				queue.append(nb)
	return []


## Cave reliée : trou dans le sol (la feature l'a publié), sol de la cave à côté, escalier dessous.
func _check_cellar(ctx: GenContext, h: ProceduralHouse, space: PhysicsDirectSpaceState3D, s: int) -> void:
	var hatch: MineHatch = ctx.mine_hatches[h.house_seed]
	check(h.ctx.data(&"mine_hatch") != null, "graine %d : maison %d, trappe non posée par la feature" % [s, h.house_seed])
	var c: Vector2 = hatch.hole.get_center()
	var above: Vector3 = h.to_global(Vector3(c.x, hatch.floor_y + 1.0, c.y))
	var hit: Dictionary = _ray(space, above, above + Vector3.DOWN * 6.0)
	var under: Node = hit.get("collider") as Node
	check(under != null and not h.is_ancestor_of(under), "graine %d : maison %d, le sol n'est pas percé au-dessus de l'escalier" % [s, h.house_seed])
	if under != null and not h.is_ancestor_of(under):
		var drop: float = above.y - 1.0 - (hit["position"] as Vector3).y
		check(drop < 2.0, "graine %d : maison %d, escalier %.2f m sous la trappe" % [s, h.house_seed, drop])
	var l0: Vector2 = c - hatch.dir * (hatch.hole.size.dot(hatch.dir.abs()) * 0.5 + 0.4)
	var beside: Vector3 = h.to_global(Vector3(l0.x, hatch.floor_y + 1.0, l0.y))
	var floor_hit: Dictionary = _ray(space, beside, beside + Vector3.DOWN * 2.0)
	check(not floor_hit.is_empty() and absf((floor_hit["position"] as Vector3).y - (beside.y - 1.0)) < 0.1, "graine %d : maison %d, pas de palier devant la trappe" % [s, h.house_seed])


func _world(n: UndergroundNetwork, at: Vector2i, y: float) -> Vector3:
	var w: Vector2 = n.to_world(n.cell_center(at))
	return Vector3(w.x, y, w.y)


## Rayon ; floor_only : ne garde que les impacts sous le plafond de la case (sol de la galerie).
func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, floor_only: bool = false, n: UndergroundNetwork = null, p: Vector2 = Vector2.ZERO) -> Dictionary:
	if not floor_only:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
	var c: UndergroundNetwork.Cell = n.cell_at_world(n.to_world(p))
	var top: float = a.y
	if c != null:
		top = UndergroundShapes.new(n).floor_at(c, p - n.cell_center(c.at)) + 1.0
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(a.x, top, a.z), b))
