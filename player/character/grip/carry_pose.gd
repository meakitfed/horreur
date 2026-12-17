class_name CarryPose
extends Resource
## Façon de porter un objet : où est la main par rapport à l'épaule, et comment elle est tournée.
## Les mêmes ressources servent au corps vu par les autres (body_offset) et aux bras en vue
## subjective (view_offset). Repère du regard : x vers l'extérieur du corps (miroir pour la main
## gauche), y vers le haut, -z vers l'avant.

@export var body_offset := Vector3(0.02, -0.2, -0.28)
@export var view_offset := Vector3(0.05, -0.09, -0.46)
## Orientation (degrés, appliqués X puis Y puis Z ; écrits pour la main droite) : de la main (pouce
## en haut, doigts vers l'avant), ou de l'objet si aim_item.
@export var rotation_degrees := Vector3.ZERO
## Les offsets et l'orientation sont ceux de l'objet et suivent exactement le regard (lampe, planche).
@export var aim_item: bool = false
## Offsets depuis le milieu des épaules (objet tenu à deux mains).
@export var centered: bool = false
## Part du tangage du regard suivie par le bras du corps (0 : bras fixe, 1 : pivote avec le regard).
@export_range(0.0, 1.0) var pitch_follow: float = 0.5


## Rotation d'une pose écrite pour la main droite (miroir pour la gauche) : X, puis Y, puis Z.
static func euler(deg: Vector3, mirror: bool) -> Basis:
	var m: float = -1.0 if mirror else 1.0
	return Basis(Vector3.RIGHT, deg_to_rad(deg.x)) * Basis(Vector3.UP, deg_to_rad(deg.y * m)) \
			* Basis(Vector3.BACK, deg_to_rad(deg.z * m))
