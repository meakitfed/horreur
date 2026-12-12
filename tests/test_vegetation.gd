extends TestCase
## Végétation (VegetationSpecies, VegetationDensity) et abords des maisons : temps de l'étape,
## espèces présentes, rien sur les routes ni dans les maisons ; pas de rupture de hauteur brutale
## autour des lots, cour toujours à la hauteur du lot (perron accessible).

const SEEDS: Array[int] = [1, 42]
const MAX_STEP_MS := 5000.0 ## large : construction des variantes à la 1re graine, machine parfois chargée
const MAX_RIM_SLOPE := 1.3 ## pente maximale autour d'un lot (le relief naturel y monte à ~1,1)


func run(tree: SceneTree) -> void:
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var ctx: GenContext = await GenPipeline.run(s, root, tree)
		_check_vegetation(ctx, root, s)
		_check_surroundings(ctx, s)
		root.queue_free()
		await tree.process_frame


func _check_vegetation(ctx: GenContext, root: Node3D, s: int) -> void:
	var ms: float = float(ctx.timings.get("vegetation", 0.0))
	check(ms < MAX_STEP_MS, "graine %d : étape végétation trop lente (%.0f ms)" % [s, ms])
	var veg: Node = root.get_node_or_null("Vegetation")
	check(veg != null, "graine %d : pas de nœud Vegetation" % s)
	if veg == null:
		return
	var counts: Dictionary = {}
	var total: int = 0
	var on_road: int = 0
	var in_house: int = 0
	var lots: Array[Lot] = ctx.all_lots()
	for node: Node in veg.get_children():
		if not node is MultiMeshInstance3D or String(node.name).contains("_far"):
			continue
		var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
		var kind: String = String(node.name).get_slice("_", 0)
		# Une variante en plusieurs pièces répète les mêmes positions : la pièce 0 suffit.
		if not String(node.name).ends_with("_p0"):
			continue
		counts[kind] = int(counts.get(kind, 0)) + mm.instance_count
		total += mm.instance_count
		for i: int in mm.instance_count:
			var o: Vector3 = mm.get_instance_transform(i).origin
			var p := Vector2(o.x, o.z)
			if ctx.roads.edge_distance(p, 4.0) < 0.0:
				on_road += 1
			for lot: Lot in lots:
				if lot.contains(p) and lot.footprint.has_point(lot.to_local(p)):
					in_house += 1
	for kind: String in ["spruce", "pine", "birch", "deadtree", "bush", "bramble", "grass", "fern"]:
		check(int(counts.get(kind, 0)) > 0, "graine %d : aucune instance de %s" % [s, kind])
	check(total > 8000 and total < 40000, "graine %d : %d plantes (attendu 8000..40000)" % [s, total])
	check(on_road == 0, "graine %d : %d plantes sur une route" % [s, on_road])
	check(in_house == 0, "graine %d : %d plantes dans une maison" % [s, in_house])
	print("graine %d : végétation %.0f ms, %d plantes %s" % [s, ms, total, counts])


func _check_surroundings(ctx: GenContext, s: int) -> void:
	var worst: float = 0.0
	var worst_at := Vector2.ZERO
	var yard_off: float = 0.0
	for lot: Lot in ctx.all_lots():
		# Rayons depuis le bord du lot vers l'extérieur : dénivelé entre deux pas de 0,5 m.
		for k: int in 48:
			var a: float = TAU * k / 48.0
			var dir := Vector2(cos(a), sin(a))
			var l0 := Vector2(clampf(dir.x * 100.0, -lot.half.x, lot.half.x), clampf(dir.y * 100.0, -lot.half.y, lot.half.y))
			var prev: float = ctx.height.sample(lot.to_world(l0))
			for step: int in range(1, 21):
				var p: Vector2 = lot.to_world(l0 + dir * step * 0.5)
				if ctx.roads.edge_distance(p, 8.0) < 2.0:
					break # talus des routes : hors sujet
				var h: float = ctx.height.sample(p)
				var slope: float = absf(h - prev) / 0.5
				if slope > worst:
					worst = slope
					worst_at = p
				prev = h
		# Devant la façade (pied du perron) : à la hauteur du lot. Assez loin du bord du lot pour que
		# l'interpolation de la grille de hauteur ne mélange pas l'extérieur.
		var front_y: float = minf(lot.footprint.end.y + 1.0, lot.half.y - ctx.height.cell * 1.5)
		for x: float in [-2.0, 0.0, 2.0]:
			var q: Vector2 = lot.to_world(Vector2(x, front_y))
			yard_off = maxf(yard_off, absf(ctx.height.sample(q) - lot.height))
	check(worst <= MAX_RIM_SLOPE, "graine %d : pente %.2f au bord d'un lot en %s" % [s, worst, worst_at])
	check(yard_off < 0.15, "graine %d : cour décalée de %.2f m de la hauteur du lot" % [s, yard_off])
	print("graine %d : abords des lots, pente max %.2f, écart de cour %.3f m" % [s, worst, yard_off])
