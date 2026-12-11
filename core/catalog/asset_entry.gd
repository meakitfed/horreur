class_name AssetEntry
extends Resource
## Une entrée du catalogue d'assets : un modèle, un matériau PBR ou une image (tableau).
## Les entrées sont produites par core/catalog/build_catalog.gd à partir de
## assets/library/catalog_source.json ; ne pas éditer catalog.tres à la main.

enum Kind { MODEL, MATERIAL, IMAGE }
enum Collision { NONE, BOX, CONVEX }

@export var id: StringName
@export var kind: Kind = Kind.MODEL
## Chemin res:// : scène glTF (MODEL), ORMMaterial3D .tres (MATERIAL) ou image (IMAGE).
@export var path: String = ""
@export var category: StringName
## Étiquettes « clé:valeur » (vocabulaire dans AssetTags).
@export var tags: PackedStringArray = PackedStringArray()
## Dimensions réelles en mètres.
## MODEL : AABB après mise à l'échelle (x largeur, y hauteur, z profondeur).
## MATERIAL : taille d'une répétition de la texture (x, y ; z = 0).
## IMAGE : largeur et hauteur de la toile (z = 0).
@export var size: Vector3 = Vector3.ZERO
## MODEL : échelle uniforme à appliquer pour obtenir la taille réelle.
@export var scale: float = 1.0
## MODEL : translation (repère du modèle avant mise à l'échelle) qui amène le point d'ancrage à l'origine
## (bas centré pour place:floor/surface, dos centré pour place:wall, haut centré pour place:ceiling*).
@export var offset: Vector3 = Vector3.ZERO
## MODEL : si non vide, ne garder que les nœuds de premier niveau dont le nom commence par
## l'un de ces préfixes (pour tirer un objet d'un modèle livré en lot, ex. une bouteille d'un lot).
@export var parts: PackedStringArray = PackedStringArray()
## Poids relatif de tirage (1 = normal).
@export var weight: float = 1.0
## Collision suggérée.
@export var collision: Collision = Collision.NONE
## MODEL : nombre de triangles mesuré (LOD 0).
@export var triangles: int = 0
## Crédit court et URL de la source (détails dans assets/library/CREDITS.md).
@export var credit: String = ""
@export var source_url: String = ""


func has_tag(tag: String) -> bool:
	return tags.has(tag)


## Valeurs d'une clé : tag_values("room") -> ["kitchen", "cellar"].
func tag_values(key: String) -> PackedStringArray:
	var out := PackedStringArray()
	var prefix: String = key + ":"
	for t: String in tags:
		if t.begins_with(prefix):
			out.append(t.substr(prefix.length()))
	return out


## MODEL : instancie le modèle à sa taille réelle, ancre à l'origine.
## Renvoie un Node3D dont l'enfant porte l'échelle et l'offset.
func instantiate() -> Node3D:
	assert(kind == Kind.MODEL, "instantiate() : %s n'est pas un modèle" % id)
	var scene: PackedScene = load(path)
	var root := Node3D.new()
	root.name = String(id)
	var model: Node3D = scene.instantiate()
	keep_parts(model, parts)
	model.scale = Vector3.ONE * scale
	model.position = offset * scale
	root.add_child(model)
	return root


## MATERIAL : le matériau PBR.
func material() -> Material:
	assert(kind == Kind.MATERIAL, "material() : %s n'est pas un matériau" % id)
	return load(path)


## IMAGE : la texture.
func texture() -> Texture2D:
	assert(kind == Kind.IMAGE, "texture() : %s n'est pas une image" % id)
	return load(path)


## Supprime les enfants directs de `root` dont le nom ne commence par aucun préfixe (rien si vide).
static func keep_parts(root: Node, prefixes: PackedStringArray) -> void:
	if prefixes.is_empty():
		return
	for ch: Node in root.get_children():
		var keep: bool = false
		for p: String in prefixes:
			if String(ch.name).begins_with(p):
				keep = true
				break
		if not keep:
			root.remove_child(ch)
			ch.free()
