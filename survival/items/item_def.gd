class_name ItemDef
extends Resource
## Définition d'un objet (items/defs/<catégorie>/<id>.tres + 1 ligne SurvivalRegistry.ITEMS).
## Le comportement vient des composants (ItemComponent) ; l'apparence de world_scene, sinon de
## mesh (couleur color si le maillage n'a pas de matériau), sinon d'une petite boîte.

@export var id: StringName = &""
@export var name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Scène posée au sol et tenue en main (facultative).
@export var world_scene: PackedScene
## Maillage de repli (centré sur son origine) et sa couleur.
@export var mesh: Mesh
@export var color: Color = Color(0.55, 0.55, 0.55)
@export var max_stack: int = 1
@export var tags: Array[StringName] = []
@export var components: Array[ItemComponent] = []

const FALLBACK_SIZE := Vector3(0.2, 0.2, 0.2)


func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


## Premier composant du type donné (script), null sinon.
func component(script: Script) -> ItemComponent:
	for c: ItemComponent in components:
		if c != null and c.get_script() == script:
			return c
	return null


## Taille de l'objet (boîte englobante de son maillage).
func size() -> Vector3:
	return mesh.get_aabb().size if mesh != null else FALLBACK_SIZE


## Nœud visuel de l'objet, centré sur son origine, sans collision.
func make_visual() -> Node3D:
	if world_scene != null:
		return world_scene.instantiate() as Node3D
	var mi := MeshInstance3D.new()
	if mesh != null:
		mi.mesh = mesh
	else:
		var box := BoxMesh.new()
		box.size = FALLBACK_SIZE
		mi.mesh = box
	if mi.mesh.surface_get_material(0) == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.8
		mi.material_override = mat
	return mi
