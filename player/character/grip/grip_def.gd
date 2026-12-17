class_name GripDef
extends Resource
## Prise d'un objet (ou d'une famille d'objets) : où la paume se pose, dans quel sens, où va la
## seconde main, comment l'objet est porté. Ajouter : grip/defs/<nom>.tres + 1 ligne dans
## GripLibrary.DEFS. Sans prise déclarée, GripLibrary.auto() en calcule une d'après la taille.
##
## Repère : celui du visuel de l'objet (ItemDef.make_visual, centré sur son origine). La main est
## décrite par deux directions dans ce repère, valables pour les deux mains : celle du pouce et
## celle des doigts (étendus). Les doigts se ferment seuls autour de la forme (FingerFit).

enum Kind {
	## Objet serré dans la paume, doigts refermés autour.
	PALM,
	## Petit objet pincé entre le pouce et l'index.
	PINCH,
}

@export var kind: Kind = Kind.PALM
## Objets concernés : ids, ou à défaut étiquettes (ItemDef.tags).
@export var items: Array[StringName] = []
@export var tags: Array[StringName] = []
@export_group("Prise principale")
## Point de l'axe de la prise (m) : la paume se pose sur la surface, en face de ce point.
@export var point := Vector3.ZERO
@export var thumb := Vector3.UP
@export var fingers := Vector3.FORWARD
@export var scale: float = 1.0
@export_group("Seconde main")
## Objet porté à deux mains : la droite le tient, la gauche le soutient à support_point ; la lampe
## passe alors sur la poitrine.
@export var two_handed: bool = false
@export var support_point := Vector3.ZERO
@export var support_thumb := Vector3.UP
@export var support_fingers := Vector3.FORWARD
@export_group("Usage")
## Partie de l'objet qui va à la bouche, au bras, sur la cible (HandAction, ActionKey.Part.ITEM).
@export var use_point := Vector3.ZERO
## Actions jouées quand on le consomme et quand on frappe avec (HandActionLibrary).
@export var use_action: StringName = &"eat"
@export var attack_action: StringName = &"strike"
@export var carry: CarryPose


## Main dans le repère de l'objet : axes (X = pouce × dos des doigts, Y = pouce, Z = dos des doigts).
static func hand_basis(p_thumb: Vector3, p_fingers: Vector3) -> Basis:
	var y: Vector3 = p_thumb.normalized()
	var z: Vector3 = (-p_fingers).normalized()
	z = (z - y * y.dot(z)).normalized()
	return Basis(y.cross(z), y, z)
