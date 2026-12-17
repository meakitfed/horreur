class_name Pickup
extends StaticBody3D
## Objet posé, ramassable : corps sur la couche Interactable.LAYER (ne bloque ni le joueur ni le
## navmesh) + Interactable « Ramasser <nom> ». L'origine est la base de l'objet (posé dessus).
## Réseau : l'interaction n'est jamais rejouée telle quelle ; net_route_interact l'adresse à
## SurvivalItems.net_pickup(key), qui envoie une demande à l'hôte (premier arrivé servi), ou celle
## d'un verbe (SurvivalItems.verb_providers, ex. « Cuire ») selon l'objet en main.

const PROMPT := "Ramasser %s"
## Plus petite boîte de visée (m) : les petits objets restent faciles à viser.
const MIN_AIM := Vector3(0.25, 0.15, 0.25)

## Adresse stable : « <graine de la maison>:<emplacement> » (butin) ou « d:<n> » (objet lâché).
var key: String = ""
var stack: ItemStack
var items: SurvivalItems
var interactable: Interactable


static func create(p_key: String, p_stack: ItemStack, p_items: SurvivalItems) -> Pickup:
	var p := Pickup.new()
	p.name = "Pickup_" + p_key.replace(":", "_")
	p.key = p_key
	p.stack = p_stack
	p.items = p_items
	return p


func _ready() -> void:
	collision_layer = Interactable.LAYER
	collision_mask = 0
	var d: ItemDef = stack.def() if stack != null else null
	var size: Vector3 = d.size() if d != null else ItemDef.FALLBACK_SIZE
	if d != null:
		var visual: Node3D = d.make_visual()
		visual.position.y = size.y * 0.5
		add_child(visual)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size.max(MIN_AIM)
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	add_child(shape)
	interactable = Interactable.new()
	interactable.gesture = &"pickup"
	interactable.prompt = PROMPT % (stack.label() if stack != null else "")
	interactable.interacted.connect(_on_interacted)
	interactable.focus_changed.connect(func(focused: bool) -> void: set_process(focused))
	add_child(interactable)
	GripPoint.add(self, Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.6, 0.0)), ActionKey.Style.NEUTRAL, true)
	set_process(false)


## Visé par le joueur local : l'invite suit l'objet en main (« Cuire <objet> » devant un réchaud).
func _process(_dt: float) -> void:
	if items != null and is_instance_valid(items) and stack != null:
		interactable.prompt = items.prompt_for(stack)


## Adresse réseau (NetInteract) : la demande de ramassage, pas l'interaction elle-même.
func net_route_interact(_it: Interactable) -> Array:
	if items == null or not is_instance_valid(items):
		return []
	return [items, &"net_pickup", [key]]


## Sans aiguillage réseau (tests, outils) : demande directe.
func _on_interacted(by: Node3D) -> void:
	if items != null and is_instance_valid(items) and (by == null or not by.has_method(&"is_local_player") or bool(by.call(&"is_local_player"))):
		items.net_pickup(key)
