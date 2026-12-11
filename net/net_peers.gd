class_name NetPeers
extends RefCounted
## État partagé du réseau lisible par tous les modules, sans dépendre de l'autoload Net
## (les tests lancés avec -s n'ont pas d'autoload).
## - loaded : pairs (autres que soi) dont la scène de partie est chargée (joueurs présents) ;
##   tenu par l'hôte et diffusé à tous.
## - world_ready : pairs (autres que soi) dont le monde courant est généré ; tenu par l'hôte seulement,
##   qui n'envoie l'état des monstres qu'à eux.

static var loaded: PackedInt32Array = PackedInt32Array()
static var world_ready: PackedInt32Array = PackedInt32Array()


static func reset() -> void:
	loaded = PackedInt32Array()
	world_ready = PackedInt32Array()


## Vrai si ce nœud décide pour le monde (hôte, ou partie solo / tests).
static func is_host(node: Node) -> bool:
	return not node.is_inside_tree() or node.multiplayer.is_server()


## Envoie un RPC à chacun des pairs donnés (jamais à soi).
static func send(node: Node, peers: PackedInt32Array, method: StringName, args: Array = []) -> void:
	if not node.is_inside_tree() or not node.multiplayer.has_multiplayer_peer():
		return
	var me: int = node.multiplayer.get_unique_id()
	for id: int in peers:
		if id != me:
			node.callv(&"rpc_id", [id, method] + args)
