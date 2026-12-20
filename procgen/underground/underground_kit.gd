class_name UndergroundKit
extends Resource
## Morceaux d'habillage des galeries (underground_kit.tres) : chemins des scènes de l'asset
## Old Mine (Quixel Megascans, Fab) une fois importé par tools/assets/import_fab.gd. Les chemins
## sont des chaînes : un morceau absent (dépôt public, release de la CI) est remplacé par sa
## version provisoire (UndergroundPlaceholders), sans erreur. Convention d'un morceau : le long
## de +X, posé au sol (y = 0), centré en travers (z = 0).

## Voûtes de roche de l'asset : plus posées (les parois de terre viennent d'UndergroundField),
## gardées pour un usage futur.
@export var rock_shells: PackedStringArray = []
## Boisage d'un tronçon (poteaux, chapeau, garnissage), ~3 m de long.
@export var timber: String = ""
## Voie ferrée (rails et traverses), ~2,5 m de long.
@export var rails: String = ""
## Wagonnet, caisses.
@export var cart: String = ""
@export var crates: String = ""
## Matériau du sol et de la roche des parois (surface), facultatif.
@export var ground_material: String = ""


## Morceau prêt à poser : maillages, leur placement dans le morceau, étendue le long de X.
class Piece:
	var meshes: Array[Mesh] = []
	var xforms: Array[Transform3D] = []
	var x0: float = 0.0
	var length: float = 1.0
	## Demi-largeur (|z| max) et hauteur (y max) : mise à l'échelle du boisage sur le profil.
	var half_z: float = 1.0
	var height: float = 1.0
	## Vrai si le morceau vient de l'asset (faux : provisoire).
	var real: bool = false


static var _cache: Dictionary[String, Piece] = {}


## Morceau de l'asset au chemin path, ou null s'il n'est pas importé.
static func load_piece(path: String) -> Piece:
	if path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path]
	var piece: Piece = null
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path) as PackedScene
		if ps != null:
			piece = _from_scene(ps.instantiate())
	_cache[path] = piece
	return piece


static func _from_scene(root: Node) -> Piece:
	var piece := Piece.new()
	piece.real = true
	var box := AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var c: Node = mi
		while c != null and c != root and c is Node3D:
			xf = (c as Node3D).transform * xf
			c = c.get_parent()
		piece.meshes.append(mi.mesh)
		piece.xforms.append(xf)
		var b: AABB = xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	root.free()
	if piece.meshes.is_empty():
		return null
	piece.x0 = box.position.x
	piece.length = maxf(box.size.x, 0.01)
	piece.half_z = maxf(absf(box.position.z), absf(box.end.z))
	piece.height = maxf(box.end.y, 0.01)
	return piece


## Matériau du sol si importé, sinon null.
func ground() -> Material:
	if ground_material.is_empty() or not ResourceLoader.exists(ground_material):
		return null
	return load(ground_material) as Material
