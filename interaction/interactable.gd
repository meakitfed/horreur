class_name Interactable
extends Node
## Composant « on peut interagir avec ceci » : enfant d'un CollisionObject3D (StaticBody3D,
## RigidBody3D, Area3D...) que le rayon du joueur (InteractionRay) peut toucher.
## Le joueur vise le corps, voit l'invite (« E  Ouvrir ») et appuie sur l'action « interact » :
## le signal interacted est émis (et la méthode interact() appelée).
##   var it := Interactable.new()
##   it.prompt = "Ouvrir"
##   it.interacted.connect(func(by: Node3D) -> void: _toggle())
##   door_body.add_child(it)
## Un corps qui ne doit pas bloquer le joueur (interrupteur) : Area3D sur la couche LAYER, ou
## StaticBody3D sur LAYER seulement (collision_layer = Interactable.LAYER).

## Couche de physique (bit) des corps qui ne servent qu'à l'interaction (couche 6).
const LAYER := 1 << 5

## Aiguillage optionnel des interactions du joueur (le réseau le pose pour rejouer l'interaction
## chez tous les joueurs) : func(it: Interactable, by: Node3D). Vide : interact() direct.
static var router: Callable = Callable()

## Émis quand le joueur interagit (by : le joueur).
signal interacted(by: Node3D)
## Le joueur commence (true) ou cesse (false) de viser cet objet.
signal focus_changed(focused: bool)

## Verbe de l'invite (« Ouvrir », « Allumer »...). Peut changer à tout moment.
@export var prompt: String = "Utiliser"
@export var enabled: bool = true
## Action jouée par le personnage qui interagit (id de HandActionLibrary : « door », « switch »,
## « pickup »… ; vide : aucune). La main vise un GripPoint enfant du corps, sinon le point visé.
@export var gesture: StringName = &""
## Portée maximale (m) ; 0 = celle du rayon.
@export var max_distance: float = 0.0

var _body: CollisionObject3D


func _enter_tree() -> void:
	_body = get_parent() as CollisionObject3D
	if _body == null:
		push_warning("Interactable : le parent de %s n'est pas un CollisionObject3D" % get_path())
		return
	_body.set_meta(&"interactable", self)


func _exit_tree() -> void:
	if _body != null and is_instance_valid(_body) and _body.get_meta(&"interactable", null) == self:
		_body.remove_meta(&"interactable")
	_body = null


## Interagit (appelé par InteractionRay) : émet interacted si l'objet est actif.
func interact(by: Node3D) -> void:
	if enabled:
		interacted.emit(by)


## Interaction voulue par le joueur (InteractionRay) : passe par `router` s'il est posé.
static func request(it: Interactable, by: Node3D) -> void:
	if router.is_valid():
		router.call(it, by)
	else:
		it.interact(by)


## L'Interactable porté par un objet touché par un rayon (null si aucun ou inactif).
static func of(collider: Object) -> Interactable:
	if collider == null or not is_instance_valid(collider) or not collider.has_meta(&"interactable"):
		return null
	var it: Interactable = collider.get_meta(&"interactable") as Interactable
	return it if it != null and is_instance_valid(it) and it.enabled else null
