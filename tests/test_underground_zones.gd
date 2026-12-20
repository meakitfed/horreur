extends TestCase
## Souterrains, contrat des zones (ctx.underground_zones) et sol des galeries : chaque case est
## dans une seule zone, chaque zone a des points au sol, au plafond et aux parois cohérents,
## les voisinages sont symétriques, chaque réseau a au moins une salle ; physiquement, sous
## chaque point au sol il y a un sol stable (presque plat, juste sous le point), au-dessus un
## plafond, et une capsule de joueur y tient debout sans toucher les parois.

const SEEDS: Array[int] = [1, 42]
const UNDERGROUND_STEP := preload("res://procgen/underground/underground_step.gd")
const KINDS: Array[StringName] = [&"room", &"gallery", &"junction", &"dead_end", &"entrance", &"stair"]
const CAPSULE_R := 0.32
const CAPSULE_H := 1.75


func run(tree: SceneTree) -> void:
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var ctx := GenContext.new(s)
		for script: Script in GenPipeline.STEPS:
			var step: GenStep = script.new()
			var out := Node3D.new()
			out.name = step.id().to_pascal_case()
			root.add_child(out)
			await step.run(ctx, out)
			if script == UNDERGROUND_STEP:
				break
		_check_contract(ctx, s)
		await physics_frames(tree, 3)
		_check_floor(ctx, root.get_world_3d().direct_space_state, s)
		root.queue_free()
		await tree.process_frame


func _check_contract(ctx: GenContext, s: int) -> void:
	var zones: Array[UndergroundZone] = ctx.underground_zones
	check(not ctx.underground.is_empty() and not zones.is_empty(), "graine %d : aucune zone souterraine" % s)
	var owner: Dictionary[String, int] = {}
	var rooms: Dictionary[int, int] = {}
	for z: UndergroundZone in zones:
		check(zones[z.id] == z, "graine %d : zone %d mal numérotée" % [s, z.id])
		check(KINDS.has(z.kind), "graine %d : zone %d de genre inconnu %s" % [s, z.id, z.kind])
		check(not z.floor_points.is_empty() and z.floor_points.size() == z.ceiling_points.size(), "graine %d : zone %d sans points au sol / plafond" % [s, z.id])
		check(z.wall_points.size() == z.wall_normals.size(), "graine %d : zone %d, parois sans normales" % [s, z.id])
		for k: int in z.floor_points.size():
			var h: float = z.ceiling_points[k].y - z.floor_points[k].y
			check(h > 1.9 or _sky(ctx, z, k), "graine %d : zone %d (%s), plafond à %.2f m du sol (%s)" % [s, z.id, z.kind, h, _cell_desc(ctx, z, k)])
		for nrm: Vector3 in z.wall_normals:
			check(absf(nrm.length() - 1.0) < 0.01, "graine %d : zone %d, normale de paroi non unitaire" % [s, z.id])
		for nb: int in z.neighbors:
			check(zones[nb].neighbors.has(z.id), "graine %d : voisinage %d -> %d à sens unique" % [s, z.id, nb])
		if z.kind == &"room":
			check(UndergroundRoomTypes.by_id(z.room_type) != null, "graine %d : salle %d d'archétype inconnu" % [s, z.id])
			if not UndergroundRoomTypes.by_id(z.room_type).dead_end:
				rooms[z.network] = rooms.get(z.network, 0) + 1
		for at: Vector2i in z.cells:
			var key: String = "%d/%s" % [z.network, at]
			check(not owner.has(key), "graine %d : case %s dans deux zones" % [s, key])
			owner[key] = z.id
	for n: UndergroundNetwork in ctx.underground:
		for at: Vector2i in n.cells:
			check(owner.has("%d/%s" % [n.id, at]), "graine %d : case %s du réseau %d sans zone" % [s, at, n.id])
		check(rooms.get(n.id, 0) > 0, "graine %d : réseau %d sans salle" % [s, n.id])
	var count: Dictionary[StringName, int] = {}
	for z: UndergroundZone in zones:
		count[z.kind] = count.get(z.kind, 0) + 1
	print("graine %d : %d zones souterraines %s" % [s, zones.size(), count])


## Sol stable sous chaque point au sol (hors escaliers : marches visuelles sur une rampe).
func _check_floor(ctx: GenContext, space: PhysicsDirectSpaceState3D, s: int) -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = CAPSULE_R
	capsule.height = CAPSULE_H
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.margin = 0.0
	var bad: int = 0
	var first: String = ""
	var total: int = 0
	for z: UndergroundZone in ctx.underground_zones:
		if z.kind == &"stair":
			continue
		for k: int in z.floor_points.size():
			total += 1
			var p: Vector3 = z.floor_points[k]
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 1.0))
			var why: String = ""
			if hit.is_empty():
				why = "pas de sol"
			elif absf((hit["position"] as Vector3).y - p.y) > 0.2:
				why = "sol à %.2f m du point" % ((hit["position"] as Vector3).y - p.y)
			elif (hit["normal"] as Vector3).y < 0.8:
				why = "sol en pente (normale %.2f)" % (hit["normal"] as Vector3).y
			else:
				var up: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.UP * 8.0))
				if up.is_empty() and not _sky(ctx, z, k):
					why = "pas de plafond"
				else:
					q.transform = Transform3D(Basis.IDENTITY, (hit["position"] as Vector3) + Vector3.UP * (CAPSULE_H * 0.5 + 0.08))
					if not space.intersect_shape(q, 1).is_empty():
						why = "capsule coincée"
			if not why.is_empty():
				bad += 1
				if first.count(" ; ") < 5:
					first += " ; zone %d (%s) point %d : %s (%s)" % [z.id, z.kind, k, why, _cell_desc(ctx, z, k)]
	check(bad == 0, "graine %d : %d/%d points au sol instables, ex. %s" % [s, bad, total, first])


## Case à ciel ouvert (tranchée, pied de puits) : ni plafond, ni hauteur sous plafond.
func _sky(ctx: GenContext, z: UndergroundZone, k: int) -> bool:
	if k >= z.cells.size():
		return false
	var c: UndergroundNetwork.Cell = ctx.underground[z.network].get_cell(z.cells[k])
	return c != null and (c.role == UndergroundNetwork.Role.TRENCH or c.shaft > 0.0)


func _cell_desc(ctx: GenContext, z: UndergroundZone, k: int) -> String:
	if k >= z.cells.size():
		return "?"
	var c: UndergroundNetwork.Cell = ctx.underground[z.network].get_cell(z.cells[k])
	return "case %s %s masque %d pente %d" % [c.at, c.module, c.mask, c.rise_dir]
