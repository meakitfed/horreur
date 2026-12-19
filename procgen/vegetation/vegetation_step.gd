extends GenStep
## Végétation et props naturels selon le biome (espèces : VegetationSpecies) : épicéas, pins,
## bouleaux et arbres morts, jeunes conifères, buissons, ronces, herbes hautes, fougères, rochers,
## souches, troncs couchés. Densité modulée par un bruit de bosquets et de clairières, renforcée
## en lisière (bords des routes et des lots) ; herbes et buissons gagnent la bordure des cours.
## Rien sur les routes ni dans les maisons ; seules les espèces « eau » trempent dans le marais.
## Rendu en MultiMesh par région (LOD lointain des conifères), collisions streamées
## (VegetationCollision).

## Regroupement pour le rendu (un MultiMesh par variante et par région), la distance d'affichage
## et le streaming des collisions.
const REGION := 64.0
const EDGE := 8.0 ## pas de pose dans les derniers mètres de la carte
const CELLS: Array[float] = [3.5, 2.2] ## une tentative de pose par cellule, par couche
const FAR_VIEW := 80.0 ## vue du LOD lointain des conifères (au-delà de la région)
## Dégagement autour des trous du terrain (m).
const HOLE_MARGIN := 0.5
const YARD_BAND := 1.8 ## bordure intérieure des lots où herbes et buissons peuvent pousser


func id() -> String:
	return "vegetation"


func run(ctx: GenContext, out: Node3D) -> void:
	ctx.nav_geometry.append(out)
	var species: Array[VegetationSpecies.Species] = VegetationSpecies.all()
	var lots: Array[Lot] = ctx.all_lots()
	var lot_boxes: Array[Rect2] = []
	for lot: Lot in lots:
		lot_boxes.append(lot.bounds(6.0))
	var density := VegetationDensity.new(ctx, species, lots)
	# placed[Vector3i(région x, région z, espèce * 64 + variante)] = [transformations, couleurs par instance]
	var placed: Dictionary = {}
	for layer: int in CELLS.size():
		await ctx.checkpoint()
		_place_layer(ctx, layer, species, density, lots, lot_boxes, placed)
	await ctx.checkpoint()
	var streamer := VegetationCollision.new()
	streamer.name = "CollisionStreamer"
	streamer.ctx = ctx
	out.add_child(streamer)
	_build(out, placed, species, streamer)


func _place_layer(ctx: GenContext, layer: int, species: Array[VegetationSpecies.Species], density: VegetationDensity,
		lots: Array[Lot], lot_boxes: Array[Rect2], placed: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng("vegetation/%d" % layer)
	var cands := PackedInt32Array()
	for i: int in species.size():
		if species[i].layer == layer:
			cands.append(i)
	var cell: float = CELLS[layer]
	var n: int = int((ctx.map_size - 2.0 * EDGE) / cell)
	var start: float = -ctx.map_size * 0.5 + EDGE
	for cj: int in n:
		for ci: int in n:
			var p := Vector2(start + (ci + rng.randf()) * cell, start + (cj + rng.randf()) * cell)
			var c: int = density.cell_of(p)
			var pick: int = density.pick(c, cands, rng.randf())
			if pick < 0:
				continue
			var sp: VegetationSpecies.Species = species[pick]
			var scale: float = rng.randf_range(0.82, 1.18)
			var clearance: float = sp.clearance * scale
			var near: int = density.near(c)
			if (near & VegetationDensity.NEAR_ROAD) != 0 and ctx.roads.edge_distance(p, 16.0) < clearance:
				continue
			if (near & VegetationDensity.NEAR_LOT) != 0 and not _lot_ok(sp, p, clearance, lots, lot_boxes):
				continue
			var h: float = ctx.height.sample(p)
			if h < ctx.water_level - 0.05 and not sp.water:
				continue
			if h < ctx.water_level - 0.6:
				continue
			var yaw: float = rng.randf() * TAU
			var v: int = rng.randi() % sp.variants.size()
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(p.x, h, p.y))
			# Couleur par instance (foliage.gdshader) : teinte, luminosité, sécheresse. Herbes et
			# buissons plus secs hors forêt ; quelques conifères mourants.
			var custom := Color(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf(), 0.0)
			if sp.kind == "spruce" or sp.kind == "pine":
				custom.b = 0.4 + custom.b * 6.0 if custom.b < 0.06 else 0.0
			else:
				custom.b = clampf(custom.b * 0.6 + density.openness(c) * 0.25 - 0.15, 0.0, 1.0)
			# Trous du terrain (tranchées des entrées de mine) : rien n'y pousse.
			if ctx.ground_holes.touches(Rect2(p, Vector2.ZERO).grow(clearance + HOLE_MARGIN)):
				continue
			var key := Vector3i(int(floor(p.x / REGION)), int(floor(p.y / REGION)), pick * 64 + v)
			if not placed.has(key):
				placed[key] = [[], []]
			var group: Array = placed[key]
			(group[0] as Array).append(xf)
			(group[1] as Array).append(custom)


## Hors des lots ; les espèces de sol de lisière poussent aussi dans la bordure intérieure de la
## cour, loin de la maison et de son entrée (façade, +Z local).
func _lot_ok(sp: VegetationSpecies.Species, p: Vector2, clearance: float, lots: Array[Lot], boxes: Array[Rect2]) -> bool:
	var yard_ok: bool = sp.layer == VegetationSpecies.Layer.GROUND and sp.edge > 0.0
	for i: int in lots.size():
		if not boxes[i].has_point(p):
			continue
		var lot: Lot = lots[i]
		if not yard_ok:
			if lot.contains(p, 2.0 + clearance):
				return false
			continue
		if not lot.contains(p, clearance):
			continue
		if lot.contains(p, -YARD_BAND):
			return false
		var l: Vector2 = lot.to_local(p)
		var fp: Rect2 = lot.footprint.grow(2.0 + clearance)
		if fp.has_point(l):
			return false
		if l.y > fp.get_center().y and absf(l.x - fp.get_center().x) < 3.0:
			return false
	return true


# ---------------------------------------------------------------------------
# Construction des nœuds
# ---------------------------------------------------------------------------

func _build(out: Node3D, placed: Dictionary, species: Array[VegetationSpecies.Species], streamer: VegetationCollision) -> void:
	var bodies: Dictionary = {} ## Vector3i(région, surface) -> StaticBody3D
	var keys: Array = placed.keys()
	keys.sort()
	for key: Vector3i in keys:
		var sp: VegetationSpecies.Species = species[key.z / 64]
		var v: int = key.z % 64
		var group: Array = placed[key]
		var xfs: Array = group[0]
		var customs: Array = group[1]
		var label: String = "%s_%d_%d_v%d" % [sp.id, key.x, key.y, v]
		var near_end: float = sp.view + REGION * 0.7
		_add_kit(out, sp.variants[v], sp, xfs, customs, label, 0.0, near_end, true)
		if not sp.far.is_empty():
			_add_kit(out, sp.far[v], sp, xfs, customs, label + "_far", near_end, FAR_VIEW + REGION * 0.7, false)
		var kit: VegetationSpecies.Kit = sp.variants[v]
		if kit.shape == null:
			continue
		var body_key := Vector3i(key.x, key.y, 0 if sp.surface == &"wood" else 1)
		if not bodies.has(body_key):
			var body := StaticBody3D.new()
			body.name = "Collision_%d_%d_%s" % [key.x, key.y, sp.surface]
			body.set_meta(&"surface", sp.surface)
			out.add_child(body)
			bodies[body_key] = body
			streamer.add_body(body, Rect2(Vector2(key.x, key.y) * REGION, Vector2(REGION, REGION)))
		for xf: Transform3D in xfs:
			var col := CollisionShape3D.new()
			col.shape = kit.shape
			col.transform = xf * kit.shape_xf
			(bodies[body_key] as StaticBody3D).add_child(col)


## Un MultiMesh par pièce de la variante, visible de `begin` à `end` m du centre de la région.
func _add_kit(out: Node3D, kit: VegetationSpecies.Kit, sp: VegetationSpecies.Species, xfs: Array,
		customs: Array, base_name: String, begin: float, end: float, near: bool) -> void:
	for k: int in kit.parts.size():
		var part: Array = kit.parts[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = sp.foliage
		mm.mesh = part[0]
		mm.instance_count = xfs.size()
		var part_xf: Transform3D = part[1]
		for i: int in xfs.size():
			mm.set_instance_transform(i, (xfs[i] as Transform3D) * part_xf)
			if sp.foliage:
				mm.set_instance_custom_data(i, customs[i] as Color)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_p%d" % [base_name, k]
		mmi.multimesh = mm
		if kit.material != null:
			mmi.material_override = kit.material
		mmi.visibility_range_begin = begin
		mmi.visibility_range_begin_margin = 6.0 if begin > 0.0 else 0.0
		mmi.visibility_range_end = end
		mmi.visibility_range_end_margin = 6.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if not near or sp.layer == VegetationSpecies.Layer.GROUND:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(mmi)
