class_name SurvivalSync
extends Node
## Réseau de la survie (nœud « Sync » de SurvivalGame, même chemin chez tous). Hôte = autorité.
## - Hôte -> propriétaire : son PerceptionProfile et ses valeurs vitales, au changement,
##   au plus tuning.profile_send_hz fois par seconde (fiable : petit et rare).
## - Client -> hôte : demandes request(action, args) -> _rpc_request ; l'hôte appelle le gestionnaire
##   enregistré (on_request(action, callable(peer_id: int, args: Array))) puis diffuse le résultat.
## - Hôte -> tous : état public broadcast(kind, args) -> gestionnaire on_public(kind, callable(args)),
##   appelé aussi chez l'hôte. Arrivée tardive / monde prêt : send_all_to(peer).
## En solo, rien ne part : les gestionnaires sont appelés directement.

var game: SurvivalGame
var _request_handlers: Dictionary[StringName, Callable] = {}
var _public_handlers: Dictionary[StringName, Callable] = {}
## Fournisseurs d'état complet pour une arrivée tardive : callable(peer_id: int).
var _late_join: Array[Callable] = []
var _send_cooldown: float = 0.0


func _init() -> void:
	name = &"Sync"


## Enregistre le traitement hôte d'une demande (une action par phase : pickup, use, drop…).
func on_request(action: StringName, handler: Callable) -> void:
	_request_handlers[action] = handler


## Enregistre l'application d'un état public diffusé par l'hôte.
func on_public(kind: StringName, handler: Callable) -> void:
	_public_handlers[kind] = handler


## Enregistre un envoi d'état complet à un pair qui arrive (monde prêt).
func on_late_join(sender: Callable) -> void:
	_late_join.append(sender)


func is_host() -> bool:
	return NetPeers.is_host(self)


## Demande d'action à l'hôte (directe si on est l'hôte).
func request(action: StringName, args: Array = []) -> void:
	if is_host():
		_handle_request(multiplayer.get_unique_id() if is_inside_tree() else 1, action, args)
	else:
		_rpc_request.rpc_id(1, action, args)


@rpc("any_peer", "reliable")
func _rpc_request(action: StringName, args: Array) -> void:
	if is_host():
		_handle_request(multiplayer.get_remote_sender_id(), action, args)


func _handle_request(peer: int, action: StringName, args: Array) -> void:
	var h: Callable = _request_handlers.get(action, Callable())
	if h.is_valid():
		h.call(peer, args)
	else:
		push_warning("SurvivalSync : demande inconnue %s" % action)


## Hôte : diffuse un état public à tous (et l'applique chez soi).
func broadcast(kind: StringName, args: Array = []) -> void:
	if not is_host():
		return
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_public", [kind, args])
	_apply_public(kind, args)


## Hôte : envoie un état public à un seul pair.
func send_public_to(peer: int, kind: StringName, args: Array = []) -> void:
	NetPeers.send(self, PackedInt32Array([peer]), &"_rpc_public", [kind, args])


@rpc("authority", "reliable")
func _rpc_public(kind: StringName, args: Array) -> void:
	_apply_public(kind, args)


func _apply_public(kind: StringName, args: Array) -> void:
	var h: Callable = _public_handlers.get(kind, Callable())
	if h.is_valid():
		h.call(args)


## Hôte : tout l'état utile à un pair qui vient d'avoir son monde prêt.
func send_all_to(peer: int) -> void:
	if not is_host() or game == null:
		return
	var stats: SurvivorStats = game.stats_of_peer(peer)
	if stats != null:
		_send_profile(stats, peer)
	for sender: Callable in _late_join:
		if sender.is_valid():  # Un compagnon retiré avec son monde n'a plus rien à dire.
			sender.call(peer)


# --------------------------------------------------------------------------- profil -> propriétaire

func _physics_process(dt: float) -> void:
	if game == null or not is_host():
		return
	_send_cooldown -= dt
	if _send_cooldown > 0.0:
		return
	var sent: bool = false
	for stats: SurvivorStats in game.all_stats():
		if not stats.profile_dirty and not stats.vitals_dirty:
			continue
		var peer: int = stats.owner_peer()
		if peer != _my_id() and NetPeers.world_ready.has(peer):
			_send_profile(stats, peer)
			sent = true
		else:
			stats.profile_dirty = false
			stats.mark_vitals_sent()
	if sent:
		_send_cooldown = 1.0 / maxf(game.tuning.profile_send_hz, 0.1)


func _send_profile(stats: SurvivorStats, peer: int) -> void:
	NetPeers.send(self, PackedInt32Array([peer]), &"_rpc_profile", [stats.owner_peer(), stats.profile.to_packed(), stats.vitals(), stats.badges()])
	stats.profile_dirty = false
	stats.mark_vitals_sent()


@rpc("authority", "reliable")
func _rpc_profile(player_id: int, profile_data: PackedFloat32Array, vitals_data: PackedFloat32Array, badge_data: Array) -> void:
	if game == null:
		return
	var stats: SurvivorStats = game.stats_of_peer(player_id)
	if stats != null:
		stats.apply_remote(profile_data, vitals_data, badge_data)


func _my_id() -> int:
	return multiplayer.get_unique_id() if is_inside_tree() else 1
