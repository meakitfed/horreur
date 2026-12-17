class_name GripPoint
extends Marker3D
## Point qu'une main peut saisir, posé sur le corps d'un Interactable (ou sous lui) : poignée de
## porte, levier, objet à ramasser. Repère : -z entre dans la surface, y vers le haut ; il suit
## l'objet (battant qui tourne). Plusieurs points : le plus proche du point visé, du côté du joueur.

## Orientation de la main imposée par ce point (NEUTRAL : celle de l'action).
@export var style: ActionKey.Style = ActionKey.Style.NEUTRAL
## Se tourne vers le joueur (objet posé, sans face avant).
@export var face_user: bool = false


## Point ajouté sous parent à xf (repère du parent).
static func add(parent: Node3D, xf: Transform3D, p_style: ActionKey.Style = ActionKey.Style.NEUTRAL, p_face_user: bool = false) -> GripPoint:
	var g := GripPoint.new()
	g.name = "GripPoint"
	g.transform = xf
	g.style = p_style
	g.face_user = p_face_user
	parent.add_child(g, true)
	return g


## Les deux poignées d'un battant (repère de HouseDoor : gonds en x = 0, faces z = 0 et z = -t).
static func add_door(door: HouseDoor) -> void:
	var x: float = door.hand * (door.size.x - DoorModels.HANDLE_IN - 0.05)
	var y: float = DoorModels.HANDLE_Y
	add(door, Transform3D(Basis.IDENTITY, Vector3(x, y, 0.05)), ActionKey.Style.GRASP)
	add(door, Transform3D(Basis(Vector3.UP, PI), Vector3(x, y, -door.size.z - 0.05)), ActionKey.Style.GRASP)
