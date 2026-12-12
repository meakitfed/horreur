class_name HeldItemView
extends RefCounted
## Objet en main, visible de tous : un visuel (ItemDef.make_visual) sous la tête du joueur
## (sous la caméra pour le joueur local, devant lui). Purement visuel, posé d'après l'état
## « held » diffusé par l'hôte.

const NODE_NAME := &"HeldItem"
## Position dans la main (repère de la caméra du joueur local, de la tête des autres).
const LOCAL_OFFSET := Vector3(0.26, -0.26, -0.48)
const REMOTE_OFFSET := Vector3(0.28, -0.5, -0.38)
## Taille maximale affichée (m) : une planche ne remplit pas l'écran.
const MAX_SIZE := 0.45


## Montre l'objet id en main du joueur (id vide : main vide).
static func show_on(player: Node, id: StringName) -> void:
	if player == null or not is_instance_valid(player):
		return
	var local: bool = not player.has_method(&"is_local_player") or bool(player.call(&"is_local_player"))
	var anchor: Node3D = player.get_node_or_null(^"Head/Camera3D" if local else ^"Head") as Node3D
	if anchor == null:
		anchor = player as Node3D
	if anchor == null:
		return
	var old: Node = anchor.get_node_or_null(NodePath(String(NODE_NAME)))
	if old != null:
		anchor.remove_child(old)
		old.queue_free()
	var d: ItemDef = SurvivalRegistry.item(id) if id != &"" else null
	if d == null:
		return
	var holder := Node3D.new()
	holder.name = NODE_NAME
	holder.position = LOCAL_OFFSET if local else REMOTE_OFFSET
	var visual: Node3D = d.make_visual()
	var longest: float = maxf(d.size().x, maxf(d.size().y, d.size().z))
	if longest > MAX_SIZE:
		visual.scale = Vector3.ONE * (MAX_SIZE / longest)
	visual.rotation.y = -0.4
	holder.add_child(visual)
	anchor.add_child(holder)


static func held_on(player: Node) -> Node3D:
	if player == null:
		return null
	for path: NodePath in [^"Head/Camera3D/HeldItem", ^"Head/HeldItem", ^"HeldItem"]:
		var n: Node3D = player.get_node_or_null(path) as Node3D
		if n != null and not n.is_queued_for_deletion():
			return n
	return null
