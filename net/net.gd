extends Node
## Autoload « Net » : session multijoueur.
## - Steam (App ID de NetConfig) : lobby « amis seulement », P2P par SteamMultiplayerPeer, invitations
##   par l'overlay, liste des lobbies des amis, rejoindre depuis Steam (« Rejoindre la partie »).
## - ENet (dev seulement, argument --net-enet) : tester à deux instances sur le même PC.
## - Liste des joueurs (roster : id de pair -> nom), vérification de version, lancement de la partie.
## Le jeu lui-même (main.gd) ne lit que : roster, session_seed, is_online(), et les signaux.

signal status_changed(text: String)
## Session ouverte (hôte : lobby créé ; client : connecté et accepté par l'hôte).
signal session_opened
## Session terminée (hôte parti, refus, erreur) : message à afficher.
signal session_closed(reason: String)
signal roster_changed
signal peer_left(id: int)
## Hôte : un client a chargé la scène de partie.
signal peer_scene_loaded(id: int)
## Liste des lobbies d'amis : [{ "lobby": int, "owner": String, "players": int }].
signal friend_lobbies_found(lobbies: Array)
## Paquet vocal reçu d'un pair.
signal voice_received(peer_id: int, data: PackedByteArray)

const GAME_SCENE: String = "res://main.tscn"
const MENU_SCENE: String = "res://menu/main_menu.tscn"

## Steam initialisé (sinon : message dans steam_error).
var steam_ok: bool = false
var steam_error: String = ""
var steam_id: int = 0
## ENet de dev autorisé (argument --net-enet).
var dev_enet: bool = false
var lobby_id: int = 0
var roster: Dictionary[int, String] = {}
var session_seed: int = 1
var in_game: bool = false
## Dernier motif de fin de session, affiché par le menu.
var last_close_reason: String = ""

var _pending_lobbies: Dictionary[int, String] = {}
var _closing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	dev_enet = OS.get_cmdline_args().has("--net-enet") or OS.get_cmdline_user_args().has("--net-enet")
	if DisplayServer.get_name() != "headless":
		_init_steam()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_join_from_command_line.call_deferred()


func _init_steam() -> void:
	if not ClassDB.class_exists(&"Steam"):
		steam_error = "GodotSteam absent du build."
		return
	var r: Dictionary = Steam.steamInitEx(NetConfig.APP_ID, true)
	if int(r.get("status", -1)) != 0:
		steam_error = "Steam n'est pas disponible (%s). Lance Steam puis relance le jeu." % str(r.get("verbal", ""))
		return
	steam_ok = true
	steam_id = Steam.getSteamID()
	Steam.lobby_created.connect(_on_lobby_created)
	Steam.lobby_joined.connect(_on_lobby_joined)
	Steam.join_requested.connect(_on_join_requested)
	Steam.lobby_data_update.connect(_on_lobby_data_update)


func is_online() -> bool:
	return multiplayer.has_multiplayer_peer() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


func my_name() -> String:
	if steam_ok:
		return Steam.getPersonaName()
	return "Joueur %d" % my_id()


# --------------------------------------------------------------------------- héberger / rejoindre

func host_steam() -> void:
	if not steam_ok:
		_fail(steam_error)
		return
	_status("Création du lobby…")
	Steam.createLobby(Steam.LOBBY_TYPE_FRIENDS_ONLY, NetConfig.MAX_PLAYERS)


func join_steam(id: int) -> void:
	if not steam_ok:
		_fail(steam_error)
		return
	leave(false)
	_status("Connexion au lobby…")
	Steam.joinLobby(id)


## Ouvre la fenêtre d'invitation de l'overlay Steam (Maj+Tab).
func invite_friends() -> void:
	if steam_ok and lobby_id != 0:
		Steam.activateGameOverlayInviteDialog(lobby_id)


## Cherche les lobbies de nos amis qui jouent à ce jeu (réponse : friend_lobbies_found).
func refresh_friend_lobbies() -> void:
	if not steam_ok:
		friend_lobbies_found.emit([])
		return
	_pending_lobbies.clear()
	var flags: int = Steam.FRIEND_FLAG_IMMEDIATE
	for i: int in Steam.getFriendCount(flags):
		var friend: int = Steam.getFriendByIndex(i, flags)
		var game: Dictionary = Steam.getFriendGamePlayed(friend)
		if game.is_empty() or int(game.get("id", 0)) != NetConfig.APP_ID:
			continue
		var lobby: int = int(game.get("lobby", 0))
		if lobby != 0:
			_pending_lobbies[lobby] = Steam.getFriendPersonaName(friend)
			Steam.requestLobbyData(lobby)
	# Les données arrivent par lobby_data_update ; on publie ce qu'on a après un court délai.
	await get_tree().create_timer(1.2).timeout
	friend_lobbies_found.emit(_collect_friend_lobbies())


func host_enet(bind_ip: String = "*") -> void:
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_ip)
	var err: Error = peer.create_server(NetConfig.ENET_PORT, NetConfig.MAX_PLAYERS)
	if err != OK:
		_fail("ENet : impossible d'ouvrir le port %d (%s)" % [NetConfig.ENET_PORT, error_string(err)])
		return
	multiplayer.multiplayer_peer = peer
	_open_as_host()


func join_enet(address: String = "127.0.0.1") -> void:
	leave(false)
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, NetConfig.ENET_PORT)
	if err != OK:
		_fail("ENet : connexion impossible (%s)" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	_status("Connexion à %s…" % address)


## Quitte la session (et le lobby Steam). go_menu : revient au menu principal.
func leave(go_menu: bool = true, reason: String = "") -> void:
	if _closing:
		return
	_closing = true
	var was_open: bool = is_online() or lobby_id != 0
	if multiplayer.has_multiplayer_peer() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if steam_ok and lobby_id != 0:
		Steam.leaveLobby(lobby_id)
	lobby_id = 0
	roster.clear()
	in_game = false
	NetPeers.reset()
	_closing = false
	if was_open:
		last_close_reason = reason
		session_closed.emit(reason)
	if go_menu:
		get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


## Partie solo : pas de réseau, le joueur local a l'id 1.
func start_solo(seed_value: int) -> void:
	leave(false)
	roster = {1: my_name()}
	session_seed = seed_value
	in_game = true
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


## Hôte : lance la partie pour tout le lobby.
func start_game() -> void:
	if not is_host():
		return
	var seed_value: int = WorldLibrary.pick()
	if steam_ok and lobby_id != 0:
		Steam.setLobbyJoinable(lobby_id, false)
	_rpc_start.rpc(seed_value)


func send_voice(data: PackedByteArray) -> void:
	NetPeers.send(self, NetPeers.loaded, &"_rpc_voice", [data])


# --------------------------------------------------------------------------- Steam

func _on_lobby_created(result: int, id: int) -> void:
	if result != Steam.RESULT_OK:
		_fail("Création du lobby refusée par Steam (code %d)." % result)
		return
	lobby_id = id
	Steam.setLobbyData(id, NetConfig.LOBBY_KEY, NetConfig.version())
	Steam.setLobbyData(id, "owner", my_name())
	var peer := SteamMultiplayerPeer.new()
	var err: Error = peer.host_with_lobby(id) as Error
	if err != OK:
		_fail("SteamMultiplayerPeer : hébergement impossible (%s)." % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	_open_as_host()


func _on_lobby_joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	if Steam.getLobbyOwner(id) == steam_id:
		return  # Notre propre lobby (l'hôte reçoit aussi ce signal).
	if response != Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS:
		_fail("Impossible de rejoindre le lobby (code %d) : partie pleine, lancée ou fermée." % response)
		return
	var version: String = Steam.getLobbyData(id, NetConfig.LOBBY_KEY)
	if version != NetConfig.version():
		Steam.leaveLobby(id)
		_fail("Version différente : l'hôte a la %s, tu as la %s." % [version if not version.is_empty() else "?", NetConfig.version()])
		return
	lobby_id = id
	var peer := SteamMultiplayerPeer.new()
	var err: Error = peer.connect_to_lobby(id) as Error
	if err != OK:
		_fail("SteamMultiplayerPeer : connexion impossible (%s)." % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	_status("Connexion à l'hôte…")


## Invitation acceptée depuis Steam (overlay ou liste d'amis).
func _on_join_requested(id: int, _friend: int) -> void:
	if in_game:
		leave(false)
	join_steam(id)


func _on_lobby_data_update(_success: int, _lobby: int, _member: int) -> void:
	pass


func _collect_friend_lobbies() -> Array:
	var out: Array = []
	for lobby: int in _pending_lobbies:
		if Steam.getLobbyData(lobby, NetConfig.LOBBY_KEY).is_empty():
			continue  # Un autre jeu sous l'App ID 480.
		out.append({
			"lobby": lobby,
			"owner": _pending_lobbies[lobby],
			"players": Steam.getNumLobbyMembers(lobby),
			"version": Steam.getLobbyData(lobby, NetConfig.LOBBY_KEY),
		})
	return out


## Lancement par Steam avec « +connect_lobby <id> » (rejoindre un ami alors que le jeu était fermé).
func _join_from_command_line() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	var i: int = args.find("+connect_lobby")
	if steam_ok and i >= 0 and i + 1 < args.size() and args[i + 1].is_valid_int():
		join_steam(args[i + 1].to_int())


# --------------------------------------------------------------------------- session

func _open_as_host() -> void:
	roster = {1: my_name()}
	in_game = false
	NetPeers.reset()
	_status("")
	session_opened.emit()
	roster_changed.emit()


func _on_connected_to_server() -> void:
	_rpc_hello.rpc_id(1, NetConfig.version(), my_name())


func _on_connection_failed() -> void:
	_fail("Connexion à l'hôte impossible.")


func _on_server_disconnected() -> void:
	leave(true, "L'hôte a quitté la partie.")


func _on_peer_connected(id: int) -> void:
	NetConfig.tune_enet(multiplayer.multiplayer_peer, id)  # Puis l'hôte attend le « bonjour » (_rpc_hello).


func _on_peer_disconnected(id: int) -> void:
	if roster.erase(id):
		var i: int = NetPeers.loaded.find(id)
		if i >= 0:
			NetPeers.loaded.remove_at(i)
		i = NetPeers.world_ready.find(id)
		if i >= 0:
			NetPeers.world_ready.remove_at(i)
		peer_left.emit(id)
		roster_changed.emit()
		if is_host():
			_rpc_roster.rpc(roster)
			_rpc_loaded.rpc(NetPeers.loaded)


## Client -> hôte : version et nom. L'hôte accepte ou refuse.
@rpc("any_peer", "reliable")
func _rpc_hello(version: String, player_name: String) -> void:
	if not is_host():
		return
	var id: int = multiplayer.get_remote_sender_id()
	var refusal: String = ""
	if version != NetConfig.version():
		refusal = "Version différente : l'hôte a la %s, tu as la %s." % [NetConfig.version(), version]
	elif in_game:
		refusal = "La partie a déjà commencé."
	elif roster.size() >= NetConfig.MAX_PLAYERS:
		refusal = "La partie est pleine."
	if not refusal.is_empty():
		_rpc_refused.rpc_id(id, refusal)
		return
	roster[id] = player_name.substr(0, 32)
	_rpc_roster.rpc(roster)
	roster_changed.emit()


@rpc("authority", "reliable")
func _rpc_refused(reason: String) -> void:
	leave(true, reason)


@rpc("authority", "reliable")
func _rpc_roster(list: Dictionary) -> void:
	var was_empty: bool = roster.is_empty()
	roster.clear()
	for id: Variant in list:
		roster[int(id)] = str(list[id])
	if was_empty and not is_host():
		_status("")
		session_opened.emit()
	roster_changed.emit()


@rpc("authority", "reliable", "call_local")
func _rpc_start(seed_value: int) -> void:
	session_seed = seed_value
	in_game = true
	NetPeers.reset()
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


## Scène de partie chargée chez l'appelant (client -> hôte).
@rpc("any_peer", "reliable")
func _rpc_scene_loaded() -> void:
	if not is_host():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if not NetPeers.loaded.has(id):
		NetPeers.loaded.append(id)
	_rpc_loaded.rpc(NetPeers.loaded)
	peer_scene_loaded.emit(id)


## Hôte -> tous : pairs dont la scène de partie est chargée (l'hôte y est toujours, implicitement).
@rpc("authority", "reliable")
func _rpc_loaded(list: PackedInt32Array) -> void:
	var out := PackedInt32Array([1])
	for id: int in list:
		if id != my_id() and not out.has(id):
			out.append(id)
	NetPeers.loaded = out


## Appelé par la scène de partie une fois chargée.
func notify_scene_loaded() -> void:
	if is_online() and not is_host():
		_rpc_scene_loaded.rpc_id(1)


@rpc("any_peer", "unreliable_ordered")
func _rpc_voice(data: PackedByteArray) -> void:
	voice_received.emit(multiplayer.get_remote_sender_id(), data)


func player_name(id: int) -> String:
	return roster.get(id, "Joueur %d" % id)


func _status(text: String) -> void:
	status_changed.emit(text)


func _fail(reason: String) -> void:
	push_warning("Net : " + reason)
	leave(false)
	last_close_reason = reason
	session_closed.emit(reason)
	_status(reason)
