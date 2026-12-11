class_name NetInteract
extends Node
## Rejoue chez tous les joueurs (dont soi) les interactions faites par un joueur : porte qui
## s'ouvre, interrupteur... Posé par la scène de partie comme Interactable.router.
## Message = chemin d'un nœud (relatif à `root`) + méthode. Par défaut, le chemin de l'Interactable
## (méthode vide = interact()). Un ancêtre peut fournir une adresse stable avec
## `net_route_interact(it) -> Array` ([nœud, &"net_méthode", [arguments]]) : utile quand
## l'Interactable n'existe pas chez tout le monde (détail des maisons chargé à proximité seulement).
## Seules les méthodes préfixées « net_ » sont appelables ainsi.

## Racine des chemins (la scène de partie).
var root: Node
## Conteneur des joueurs (enfants nommés par id de pair) : pour retrouver qui a interagi.
var players: Node


func route(it: Interactable, _by: Node3D) -> void:
	var target: Node = it
	var method: StringName = &""
	var args: Array = []
	var n: Node = it.get_parent()
	while n != null and n != root:
		if n.has_method(&"net_route_interact"):
			var call: Array = n.call(&"net_route_interact", it)
			if call.size() == 3:
				target = call[0]
				method = call[1]
				args = call[2]
				break
		n = n.get_parent()
	var path: NodePath = root.get_path_to(target)
	_rpc_interact(path, method, args)  # Chez soi d'abord, tout de suite.
	NetPeers.send(self, NetPeers.loaded, &"_rpc_interact", [path, method, args])


@rpc("any_peer", "reliable")
func _rpc_interact(path: NodePath, method: StringName, args: Array) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	var node: Node = root.get_node_or_null(path)
	if node == null:
		return  # Pas (encore) chez ce joueur : monde en cours de génération, détail non chargé.
	if method.is_empty():
		if node is Interactable:
			var by: Node3D = players.get_node_or_null(str(sender)) as Node3D if players != null else null
			(node as Interactable).interact(by)
	elif String(method).begins_with("net_") and node.has_method(method):
		node.callv(method, args)
