extends GenStep
## Végétation et props selon le biome : arbres morts, rochers, souches, troncs couchés,
## fougères, branches. Rien sur les routes ni sur les lots ; seuls arbres, souches et
## troncs peuvent tremper dans le marais. Rendu en MultiMesh par région, collisions simples.

const CELL := 3.5 ## une tentative de pose par cellule (position tirée dans la cellule)
## Regroupement pour le rendu (un MultiMesh par variante et par région), la distance d'affichage
## et le streaming des collisions (VegetationCollision).
const REGION := 64.0
const EDGE := 8.0 ## pas de pose dans les derniers mètres de la carte
const TREE_VARIANTS := 10

## Prototypes : [id, source, distance d'affichage, dégagement (m), collision, surface, ombre].
## source : "tree" = arbre mort procédural, sinon modèle res://assets/models/<source>/.
## collision : "" aucune, "trunk" cylindre du tronc, "convex" enveloppe du modèle.
const PROTOS: Array[Array] = [
	[&"tree", "tree", 70.0, 1.3, "trunk", &"wood", true],
	[&"rock", "rock_moss_set_02", 55.0, 1.2, "convex", &"stone", true],
	[&"boulder", "boulder_01", 60.0, 1.6, "convex", &"stone", true],
	[&"stump", "tree_stump_01", 40.0, 1.0, "convex", &"wood", true],
	[&"stump2", "tree_stump_02", 40.0, 1.0, "convex", &"wood", true],
	[&"log", "dead_tree_trunk", 45.0, 2.5, "convex", &"wood", true],
	[&"log2", "dead_tree_trunk_02", 45.0, 2.5, "convex", &"wood", true],
	[&"fern", "fern_02", 32.0, 0.6, "", &"", false],
	[&"branches", "dry_branches_medium_01", 25.0, 1.0, "", &"", false],
]
## Probabilité de pose par cellule, par biome : [forêt, champ, marais, bâti].
## Les modèles Poly Haven (souches, troncs, branches, rocher) sont lourds (40k-100k triangles) : peu nombreux.
const DENSITY: Dictionary = {
	&"tree": [0.42, 0.05, 0.16, 0.02],
	&"rock": [0.04, 0.025, 0.0, 0.005],
	&"boulder": [0.005, 0.004, 0.0, 0.0],
	&"stump": [0.007, 0.003, 0.012, 0.0],
	&"stump2": [0.007, 0.003, 0.012, 0.0],
	&"log": [0.004, 0.0, 0.004, 0.0],
	&"log2": [0.004, 0.0, 0.004, 0.0],
	&"fern": [0.22, 0.02, 0.0, 0.0],
	&"branches": [0.015, 0.006, 0.0, 0.008],
}
const WATER_OK: Array[StringName] = [&"tree", &"stump", &"stump2", &"log", &"log2"]
const BARK := preload("res://env/materials/bark.tres")


## Pièces de maillage d'une variante : [Mesh, Transform3D] et forme de collision.
class Kit:
	var parts: Array[Array] = []
	var shape: Shape3D
	var shape_xf := Transform3D.IDENTITY


## Variantes par prototype, construites une fois par session (déterministes).
static var _variants: Dictionary = {}


func id() -> String:
	return "vegetation"


func run(ctx: GenContext, out: Node3D) -> void:
	ctx.nav_geometry.append(out)
	_ensure_variants()
	var rng: RandomNumberGenerator = ctx.rng(id())
	var lots: Array[Lot] = ctx.all_lots()
	var lot_boxes: Array[Rect2] = []
	for lot: Lot in lots:
		lot_boxes.append(lot.bounds(4.0))
	# regions[Vector2i][proto] = Array[Transform3D] ; aussi l'indice de variante.
	var placed: Dictionary = {}
	var n: int = int((ctx.map_size - 2.0 * EDGE) / CELL)
	var start: float = -ctx.map_size * 0.5 + EDGE
	for cj: int in n:
		for ci: int in n:
			var p := Vector2(start + (ci + rng.randf()) * CELL, start + (cj + rng.randf()) * CELL)
			var roll: float = rng.randf()
			var yaw: float = rng.randf() * TAU
			var scale: float = rng.randf_range(0.8, 1.2)
			var variant_roll: int = rng.randi()
			var proto: int = _pick(ctx, p, roll)
			if proto < 0:
				continue
			var def: Array = PROTOS[proto]
			var clearance: float = def[3] * scale
			if not _free(ctx, p, clearance, lots, lot_boxes):
				continue
			var h: float = ctx.height.sample(p)
			if h < ctx.water_level - 0.05 and not WATER_OK.has(def[0]):
				continue
			if h < ctx.water_level - 0.6:
				continue
			var variants: Array = _variants[def[0]]
			var v: int = variant_roll % variants.size()
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(p.x, h, p.y))
			var region := Vector2i(int(floor(p.x / REGION)), int(floor(p.y / REGION)))
			var key := Vector3i(region.x, region.y, proto * 64 + v)
			if not placed.has(key):
				placed[key] = []
			(placed[key] as Array).append(xf)
	await ctx.checkpoint()
	var streamer := VegetationCollision.new()
	streamer.name = "CollisionStreamer"
	streamer.ctx = ctx
	out.add_child(streamer)
	_build(out, placed, streamer)


func _pick(ctx: GenContext, p: Vector2, roll: float) -> int:
	var w: PackedFloat32Array = ctx.biomes.weights_at(p)
	var acc: float = 0.0
	for i: int in PROTOS.size():
		var dens: Array = DENSITY[PROTOS[i][0]]
		for b: int in 4:
			acc += float(dens[b]) * w[b]
		if roll < acc:
			return i
	return -1


func _free(ctx: GenContext, p: Vector2, clearance: float, lots: Array[Lot], boxes: Array[Rect2]) -> bool:
	if ctx.roads.edge_distance(p, 16.0) < clearance:
		return false
	for i: int in lots.size():
		if boxes[i].has_point(p) and lots[i].contains(p, 2.0 + clearance):
			return false
	return true


# ---------------------------------------------------------------------------
# Construction des nœuds
# ---------------------------------------------------------------------------

func _build(out: Node3D, placed: Dictionary, streamer: VegetationCollision) -> void:
	var bodies: Dictionary = {} ## Vector3i(region, surface) -> StaticBody3D
	var keys: Array = placed.keys()
	keys.sort()
	for key: Vector3i in keys:
		var proto: int = key.z / 64
		var def: Array = PROTOS[proto]
		var variant: Kit = (_variants[def[0]] as Array)[key.z % 64]
		var xfs: Array = placed[key]
		for part: Array in variant.parts:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = xfs.size()
			var part_xf: Transform3D = part[1]
			for i: int in xfs.size():
				mm.set_instance_transform(i, (xfs[i] as Transform3D) * part_xf)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d_v%d_p%d" % [def[0], key.x, key.y, key.z % 64, variant.parts.find(part)]
			mmi.multimesh = mm
			if def[1] == "tree":
				mmi.material_override = BARK
			mmi.visibility_range_end = float(def[2]) + REGION * 0.7
			mmi.visibility_range_end_margin = 6.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if not def[6]:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.add_child(mmi)
		if variant.shape == null:
			continue
		var surface: StringName = def[5]
		var body_key := Vector3i(key.x, key.y, 0 if surface == &"wood" else 1)
		if not bodies.has(body_key):
			var body := StaticBody3D.new()
			body.name = "Collision_%d_%d_%s" % [key.x, key.y, surface]
			body.set_meta(&"surface", surface)
			out.add_child(body)
			bodies[body_key] = body
			streamer.add_body(body, Rect2(Vector2(key.x, key.y) * REGION, Vector2(REGION, REGION)))
		for xf: Transform3D in xfs:
			var col := CollisionShape3D.new()
			col.shape = variant.shape
			col.transform = xf * variant.shape_xf
			(bodies[body_key] as StaticBody3D).add_child(col)


# ---------------------------------------------------------------------------
# Variantes (maillages et formes partagés)
# ---------------------------------------------------------------------------

static func _ensure_variants() -> void:
	if not _variants.is_empty():
		return
	for def: Array in PROTOS:
		var list: Array[Kit] = []
		var source: String = def[1]
		if source == "tree":
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for i: int in TREE_VARIANTS:
				var height: float = rng.randf_range(5.5, 9.5)
				var radius: float = height * rng.randf_range(0.026, 0.032)
				var v := Kit.new()
				v.parts.append([DeadTreeMesh.build(1000 + i * 7, height, radius, 4), Transform3D.IDENTITY])
				var cyl := CylinderShape3D.new()
				cyl.radius = radius
				cyl.height = height * 0.5
				v.shape = cyl
				v.shape_xf = Transform3D(Basis.IDENTITY, Vector3(0.0, height * 0.25, 0.0))
				list.append(v)
		else:
			list = _model_variants(source, def[4] == "convex")
		_variants[def[0]] = list


## Un modèle composé de plusieurs objets séparés (lot de rochers, de fougères) donne une
## variante par objet, recentrée ; un modèle d'un seul tenant donne une variante.
static func _model_variants(model: String, convex: bool) -> Array[Kit]:
	var scene: PackedScene = load("res://assets/models/%s/%s.gltf" % [model, model])
	var root: Node = scene.instantiate()
	var parts: Array[Array] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != root:
			xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		parts.append([mi.mesh, xf])
	root.free()
	var list: Array[Kit] = []
	var split: bool = model in ["rock_moss_set_02", "fern_02"]
	if split:
		for part: Array in parts:
			var v := Kit.new()
			var xf: Transform3D = part[1]
			xf.origin = Vector3(0.0, xf.origin.y, 0.0)
			v.parts.append([part[0], xf])
			list.append(v)
	else:
		var v := Kit.new()
		v.parts = parts
		list.append(v)
	if convex:
		for v: Kit in list:
			v.shape = _convex(v.parts[0][0])
			v.shape_xf = v.parts[0][1]
	return list


## Enveloppe convexe d'un sous-échantillon des sommets : rapide même sur un modèle lourd.
static func _convex(mesh: Mesh) -> ConvexPolygonShape3D:
	var verts := PackedVector3Array()
	for si: int in mesh.get_surface_count():
		verts.append_array(mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX])
	var stride: int = maxi(verts.size() / 400, 1)
	var pts := PackedVector3Array()
	for i: int in range(0, verts.size(), stride):
		pts.append(verts[i])
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	return shape
