class_name HeldItemView
extends RefCounted
## Objet en main, visible de tous, d'après l'état « held » diffusé par l'hôte. Le joueur le tient
## vraiment : son corps et ses bras en vue subjective le portent dans la main (PlayerAvatar,
## HandProps), avec la prise de GripLibrary (player/character/grip/).


static func _avatar(player: Node) -> PlayerAvatar:
	if player == null or not is_instance_valid(player) or not player.has_method(&"avatar"):
		return null
	return player.call(&"avatar") as PlayerAvatar


## Montre l'objet id en main du joueur (id vide : main vide).
static func show_on(player: Node, id: StringName) -> void:
	var a: PlayerAvatar = _avatar(player)
	if a != null:
		a.hold_item(id)


## Nœud de l'objet tenu (celui que cette machine voit), null sinon.
static func held_on(player: Node) -> Node3D:
	var a: PlayerAvatar = _avatar(player)
	return a.held_node() if a != null else null
