extends Node
## Autoload CharacterSync : synchronise le choix de personnage (CharacterChoice) dans le lobby et
## en partie. Chaque client envoie son choix à l'hôte ; l'hôte tient la liste (id de pair ->
## personnage) et la diffuse à tous à chaque changement et à chaque arrivée/départ de joueur.


func _ready() -> void:
	var net: Node = get_node_or_null(^"/root/Net")
	if net != null:
		net.connect(&"roster_changed", _on_roster_changed)


## Choix du joueur local (menu) : appliqué tout de suite et transmis.
func choose(index: int) -> void:
	CharacterChoice.set_mine(index)
	_publish()


func _on_roster_changed() -> void:
	_publish()


func _publish() -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	if multiplayer.is_server():
		_store(multiplayer.get_unique_id(), CharacterChoice.mine)
	else:
		_rpc_choose.rpc_id(1, CharacterChoice.mine)


## Client -> hôte : mon personnage.
@rpc("any_peer", "reliable")
func _rpc_choose(index: int) -> void:
	if multiplayer.is_server():
		_store(multiplayer.get_remote_sender_id(), index)


func _store(id: int, index: int) -> void:
	var list: Dictionary = CharacterChoice.by_peer.duplicate()
	list[id] = clampi(index, 0, CharacterRoster.count() - 1)
	# Oublie les pairs partis.
	var net: Node = get_node_or_null(^"/root/Net")
	if net != null:
		var roster: Dictionary = net.get(&"roster")
		for k: Variant in list.keys():
			if not roster.has(int(k)) and int(k) != id:
				list.erase(k)
	CharacterChoice.set_all(list)
	_rpc_all.rpc(list)


## Hôte -> tous : la liste complète.
@rpc("authority", "reliable")
func _rpc_all(list: Dictionary) -> void:
	CharacterChoice.set_all(list)
