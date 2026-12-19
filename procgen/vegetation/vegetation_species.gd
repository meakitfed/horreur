class_name VegetationSpecies
extends RefCounted
## Registre des espèces de végétation et de props naturels (une ligne par espèce) et construction
## de leurs variantes : maillages et formes partagés, construits une fois par session (déterministes).

enum Layer { TALL, GROUND } ## couche de pose : grands éléments, sol (plus serrée)

## Colonnes : [id, genre, couche, densité [forêt, champ, marais, bâti], dégagement (m), vue (m),
##   collision, surface, groupement, lisière, eau].
## - genre : spruce, pine (conifères avec LOD lointain), birch, dead (arbres nus), firling, pineling
##   (jeunes conifères), bush, bramble, grass, ou « model:<nom> » (res://assets/models/<nom>/)
##   ou « model:res://…/<id>.gltf » (bibliothèque, ex. import Fab).
## - densité : probabilité de pose par cellule de la couche, par biome.
## - vue : distance d'affichage (m) au-delà de la région ; conifères : vue du modèle proche.
## - collision : "" aucune, "trunk" cylindre du tronc, "convex" enveloppe du modèle.
## - groupement : > 0 en bosquets (bruit), < 0 plutôt dans les clairières, 0 uniforme.
## - lisière : surplus de densité au bord des routes et des lots ; une espèce de sol avec lisière
##   pousse aussi dans la bordure intérieure des lots (hors maison et entrée).
## - eau : peut tremper dans le marais.
## Les modèles Poly Haven (souches, troncs, branches, rochers, fougères) sont lourds : peu nombreux.
const TABLE: Array[Array] = [
	[&"spruce", "spruce", Layer.TALL, [0.2, 0.018, 0.02, 0.008], 1.4, 38.0, "trunk", &"wood", 0.9, 0.0, false],
	[&"pine", "pine", Layer.TALL, [0.09, 0.014, 0.0, 0.006], 1.4, 38.0, "trunk", &"wood", 0.6, 0.0, false],
	[&"birch", "birch", Layer.TALL, [0.05, 0.02, 0.05, 0.008], 1.2, 45.0, "trunk", &"wood", 0.3, 0.6, true],
	[&"deadtree", "dead", Layer.TALL, [0.035, 0.012, 0.1, 0.006], 1.2, 70.0, "trunk", &"wood", -0.2, 0.0, true],
	[&"rock", "model:rock_moss_set_02", Layer.TALL, [0.035, 0.022, 0.0, 0.005], 1.2, 55.0, "convex", &"stone", 0.0, 0.0, false],
	[&"boulder", "model:boulder_01", Layer.TALL, [0.005, 0.004, 0.0, 0.0], 1.6, 60.0, "convex", &"stone", 0.0, 0.0, false],
	[&"stump", "model:tree_stump_01", Layer.TALL, [0.007, 0.003, 0.012, 0.0], 1.0, 40.0, "convex", &"wood", 0.4, 0.0, true],
	[&"stump2", "model:tree_stump_02", Layer.TALL, [0.007, 0.003, 0.012, 0.0], 1.0, 40.0, "convex", &"wood", 0.4, 0.0, true],
	[&"log", "model:dead_tree_trunk", Layer.TALL, [0.004, 0.0, 0.004, 0.0], 2.5, 45.0, "convex", &"wood", 0.4, 0.0, true],
	[&"log2", "model:dead_tree_trunk_02", Layer.TALL, [0.004, 0.0, 0.004, 0.0], 2.5, 45.0, "convex", &"wood", 0.4, 0.0, true],
	[&"firling", "firling", Layer.GROUND, [0.035, 0.008, 0.004, 0.004], 0.7, 30.0, "", &"", -0.5, 0.8, false],
	[&"pineling", "pineling", Layer.GROUND, [0.015, 0.006, 0.0, 0.002], 0.7, 30.0, "", &"", -0.5, 0.8, false],
	[&"bush", "bush", Layer.GROUND, [0.04, 0.03, 0.025, 0.02], 0.6, 30.0, "", &"", 0.3, 2.5, false],
	[&"bramble", "bramble", Layer.GROUND, [0.03, 0.03, 0.01, 0.025], 0.5, 26.0, "", &"", 0.3, 3.0, false],
	[&"grass", "grass", Layer.GROUND, [0.05, 0.3, 0.25, 0.1], 0.3, 22.0, "", &"", -0.7, 2.0, true],
	[&"fern", "model:fern_02", Layer.GROUND, [0.085, 0.008, 0.0, 0.0], 0.6, 32.0, "", &"", 0.6, 0.0, false],
	[&"branches", "model:dry_branches_medium_01", Layer.GROUND, [0.006, 0.0025, 0.0, 0.003], 1.0, 25.0, "", &"", 0.0, 0.0, false],
]
const BARK := preload("res://env/materials/bark.tres")


## Pièces de maillage d'une variante ([Mesh, Transform3D]), matériau imposé et forme de collision.
class Kit:
	var parts: Array[Array] = []
	var material: Material
	var shape: Shape3D
	var shape_xf := Transform3D.IDENTITY


class Species:
	var id: StringName
	var kind: String
	var layer: int
	var density: PackedFloat32Array
	var clearance: float
	var view: float
	var collision: String
	var surface: StringName
	var cluster: float
	var edge: float
	var water: bool
	## Feuillage en cartes : couleur par instance (INSTANCE_CUSTOM de foliage.gdshader).
	var foliage: bool = false
	var variants: Array[Kit] = []
	## Version allégée pour le lointain (même indice que variants), vide sans LOD.
	var far: Array[Kit] = []


static var _all: Array[Species] = []


## Toutes les espèces, variantes construites (ordre du registre).
static func all() -> Array[Species]:
	if _all.is_empty():
		for row: Array in TABLE:
			_all.append(_make(row))
	return _all


static func _make(row: Array) -> Species:
	var sp := Species.new()
	sp.id = row[0]
	sp.kind = row[1]
	sp.layer = row[2]
	sp.density = PackedFloat32Array(row[3])
	sp.clearance = row[4]
	sp.view = row[5]
	sp.collision = row[6]
	sp.surface = row[7]
	sp.cluster = row[8]
	sp.edge = row[9]
	sp.water = row[10]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(sp.id))
	match sp.kind:
		"spruce", "pine":
			sp.foliage = true
			var style: int = ConiferMesh.Style.SPRUCE if sp.kind == "spruce" else ConiferMesh.Style.PINE
			for i: int in 4:
				var h: float = rng.randf_range(9.0, 16.0) if style == ConiferMesh.Style.SPRUCE else rng.randf_range(11.0, 18.0)
				var s: int = rng.randi()
				sp.variants.append(_trunk_kit(ConiferMesh.build(s, h, style, false), null, h, ConiferMesh.trunk_radius(h, style)))
				sp.far.append(_mesh_kit(ConiferMesh.build(s, h, style, true), null))
		"birch", "dead":
			var birch: bool = sp.kind == "birch"
			for i: int in (3 if birch else 4):
				var h: float = rng.randf_range(7.0, 12.0) if birch else rng.randf_range(5.5, 9.5)
				var r: float = h * (rng.randf_range(0.018, 0.022) if birch else rng.randf_range(0.026, 0.032))
				var mat: Material = FoliageAtlas.birch_bark() if birch else BARK
				sp.variants.append(_trunk_kit(DeadTreeMesh.build(rng.randi(), h, r, 4), mat, h, r))
		"firling", "pineling":
			sp.foliage = true
			var atlas: int = FoliageAtlas.Atlas.FIR if sp.kind == "firling" else FoliageAtlas.Atlas.PINE
			for i: int in 2:
				sp.variants.append(_mesh_kit(CardPlantMesh.sapling(atlas, i * 2, rng.randf_range(0.9, 2.2), rng.randi()), null))
		"bush", "bramble":
			sp.foliage = true
			var look: StringName = &"bramble" if sp.kind == "bramble" else &""
			for i: int in (3 if look == &"" else 2):
				var h: float = rng.randf_range(0.8, 1.5) if look == &"" else rng.randf_range(0.5, 0.9)
				sp.variants.append(_mesh_kit(CardPlantMesh.bush(FoliageAtlas.Atlas.SHRUB, i, h, rng.randi(), look), null))
		"grass":
			sp.foliage = true
			for i: int in 3:
				sp.variants.append(_mesh_kit(CardPlantMesh.grass(rng.randf_range(0.55, 0.85), rng.randi()), null))
		_:
			var model: String = sp.kind.trim_prefix("model:")
			sp.variants = _model_variants(model, sp.collision == "convex")
	return sp


static func _mesh_kit(mesh: Mesh, mat: Material) -> Kit:
	var k := Kit.new()
	k.parts.append([mesh, Transform3D.IDENTITY])
	k.material = mat
	return k


## Arbre : collision = cylindre sur la moitié basse du tronc.
static func _trunk_kit(mesh: Mesh, mat: Material, height: float, radius: float) -> Kit:
	var k: Kit = _mesh_kit(mesh, mat)
	var cyl := CylinderShape3D.new()
	cyl.radius = maxf(radius, 0.12)
	cyl.height = height * 0.5
	k.shape = cyl
	k.shape_xf = Transform3D(Basis.IDENTITY, Vector3(0.0, height * 0.25, 0.0))
	return k


## Un modèle composé de plusieurs objets séparés (lot de rochers, de fougères) donne une
## variante par objet, recentrée ; un modèle d'un seul tenant donne une variante.
static func _model_variants(model: String, convex: bool) -> Array[Kit]:
	var path: String = model if model.begins_with("res://") else "res://assets/models/%s/%s.gltf" % [model, model]
	var scene: PackedScene = load(path)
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
	if model in ["rock_moss_set_02", "fern_02"]:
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
