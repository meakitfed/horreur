extends Control
## Menu d'entrée (scène principale du jeu). Pages : accueil, personnage (CharacterPicker), rejoindre
## (lobbies des amis Steam), lobby (joueurs, choix du personnage, lancer la partie), options. Toute la session réseau est dans l'autoload Net.

const SANDBOX_SCENE := "res://sandbox/sandbox.tscn"

var _net: Node
var _page: Control
var _status: Label
var _roster_box: VBoxContainer
var _lobby_list: VBoxContainer
var _start_button: Button
var _on_lobby_page: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Settings.ensure_loaded()
	AssetPrewarm.start()
	if SpeechEngine.available() and DisplayServer.get_name() != "headless":
		VoiceText.shared(get_tree())  # Moteur chargé dès le menu.
	MenuStyle.background(self)
	_net = get_node_or_null(^"/root/Net")
	var version := MenuStyle.label("v" + NetConfig.version(), MenuStyle.DIM, 13)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -120.0
	version.offset_top = -30.0
	add_child(version)
	_net.connect(&"status_changed", _on_status)
	_net.connect(&"session_opened", _show_lobby)
	_net.connect(&"session_closed", _on_session_closed)
	_net.connect(&"roster_changed", _refresh_roster)
	_net.connect(&"friend_lobbies_found", _on_friend_lobbies)
	if bool(_net.call(&"is_online")) and not bool(_net.get(&"in_game")):
		_show_lobby()
	else:
		_show_home()
		var reason: String = _net.get(&"last_close_reason")
		if not reason.is_empty():
			_on_status(reason)
			_net.set(&"last_close_reason", "")


func _new_page() -> VBoxContainer:
	if _page != null:
		_page.queue_free()
	_on_lobby_page = false
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_page = holder
	return MenuStyle.column(holder)


func _add_status(box: VBoxContainer) -> void:
	_status = MenuStyle.label("", MenuStyle.ERROR, 15)
	box.add_child(_status)


func _on_status(text: String) -> void:
	if _status != null and is_instance_valid(_status):
		_status.text = text


# --------------------------------------------------------------------------- accueil

func _show_home() -> void:
	var box: VBoxContainer = _new_page()
	box.add_child(MenuStyle.title("HORREUR", 64))
	var steam_ok: bool = _net.get(&"steam_ok")
	if steam_ok:
		box.add_child(MenuStyle.label("Steam : %s" % str(_net.call(&"my_name"))))
	else:
		box.add_child(MenuStyle.label(str(_net.get(&"steam_error")), MenuStyle.ERROR))
	box.add_child(Control.new())
	var host := MenuStyle.button("Héberger une partie", func() -> void: _net.call(&"host_steam"))
	host.disabled = not steam_ok
	box.add_child(host)
	var join := MenuStyle.button("Rejoindre un ami", _show_join)
	join.disabled = not steam_ok
	box.add_child(join)
	box.add_child(MenuStyle.button("Jouer seul", func() -> void: _net.call(&"start_solo", WorldCache.solo_seed(WorldLibrary.pick()))))
	box.add_child(MenuStyle.button("Bac à sable", _open_sandbox))
	var who: String = CharacterRoster.get_def(CharacterChoice.mine)["name"]
	box.add_child(MenuStyle.button("Personnage : %s" % who, _show_character))
	if bool(_net.get(&"dev_enet")):
		box.add_child(MenuStyle.button("[dev] Héberger en LAN", func() -> void: _net.call(&"host_enet")))
		box.add_child(MenuStyle.button("[dev] Rejoindre 127.0.0.1", func() -> void: _net.call(&"join_enet", "127.0.0.1")))
	box.add_child(MenuStyle.button("Options", _show_options))
	box.add_child(MenuStyle.button("Quitter", func() -> void: get_tree().quit()))
	_add_status(box)
	host.grab_focus.call_deferred()


## Bac à sable : seul, sans session ni monde généré. in_game : la pause sait revenir au menu, et le personnage est connu.
func _open_sandbox() -> void:
	_net.call(&"leave", false)
	var roster: Dictionary[int, String] = {1: str(_net.call(&"my_name"))}
	_net.set(&"roster", roster)
	_net.set(&"in_game", true)
	get_tree().change_scene_to_file.call_deferred(SANDBOX_SCENE)


func _show_character() -> void:
	var box: VBoxContainer = _new_page()
	box.add_child(MenuStyle.title("Personnage", 34))
	box.add_child(CharacterPicker.new())
	box.add_child(MenuStyle.button("Retour", _show_home))


func _show_options() -> void:
	var box: VBoxContainer = _new_page()
	var panel := OptionsPanel.new()
	panel.closed.connect(_show_home)
	box.add_child(panel)


func _on_session_closed(reason: String) -> void:
	_show_home()
	_on_status(reason)


# --------------------------------------------------------------------------- rejoindre

func _show_join() -> void:
	var box: VBoxContainer = _new_page()
	box.add_child(MenuStyle.title("Rejoindre un ami", 34))
	box.add_child(MenuStyle.label("Parties de tes amis Steam. Tu peux aussi accepter une invitation Steam (Maj+Tab)."))
	_lobby_list = VBoxContainer.new()
	_lobby_list.add_theme_constant_override(&"separation", 8)
	box.add_child(_lobby_list)
	_lobby_list.add_child(MenuStyle.label("Recherche…"))
	box.add_child(MenuStyle.button("Actualiser", _refresh_join))
	box.add_child(MenuStyle.button("Retour", _show_home))
	_add_status(box)
	_refresh_join()


func _refresh_join() -> void:
	if _lobby_list != null and is_instance_valid(_lobby_list):
		for c: Node in _lobby_list.get_children():
			c.queue_free()
		_lobby_list.add_child(MenuStyle.label("Recherche…"))
	_net.call(&"refresh_friend_lobbies")


func _on_friend_lobbies(lobbies: Array) -> void:
	if _lobby_list == null or not is_instance_valid(_lobby_list):
		return
	for c: Node in _lobby_list.get_children():
		c.queue_free()
	if lobbies.is_empty():
		_lobby_list.add_child(MenuStyle.label("Aucun ami n'héberge de partie pour l'instant."))
		return
	for entry: Dictionary in lobbies:
		var lobby: int = int(entry["lobby"])
		var text: String = "%s  —  %d/%d joueurs" % [entry["owner"], int(entry["players"]), NetConfig.MAX_PLAYERS]
		if str(entry["version"]) != NetConfig.version():
			text += "  (version %s)" % entry["version"]
		_lobby_list.add_child(MenuStyle.button(text, func() -> void: _net.call(&"join_steam", lobby)))


# --------------------------------------------------------------------------- lobby

func _show_lobby() -> void:
	var box: VBoxContainer = _new_page()
	_on_lobby_page = true
	box.add_child(MenuStyle.title("Lobby", 40))
	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override(&"separation", 6)
	box.add_child(_roster_box)
	box.add_child(CharacterPicker.new())
	var is_host: bool = _net.call(&"is_host")
	if is_host:
		if int(_net.get(&"lobby_id")) != 0:
			box.add_child(MenuStyle.button("Inviter des amis (Steam)", func() -> void: _net.call(&"invite_friends")))
		_start_button = MenuStyle.button("Lancer la partie", func() -> void: _net.call(&"start_game"))
		box.add_child(_start_button)
	else:
		box.add_child(MenuStyle.label("En attente du lancement par l'hôte…"))
	box.add_child(MenuStyle.button("Quitter le lobby", func() -> void:
		_net.call(&"leave", false)
		_show_home()))
	_add_status(box)
	_refresh_roster()


func _refresh_roster() -> void:
	if not _on_lobby_page or _roster_box == null or not is_instance_valid(_roster_box):
		return
	for c: Node in _roster_box.get_children():
		c.queue_free()
	var roster: Dictionary = _net.get(&"roster")
	var ids: Array = roster.keys()
	ids.sort()
	for id: Variant in ids:
		var suffix: String = "  (hôte)" if int(id) == 1 else ""
		_roster_box.add_child(MenuStyle.label(str(roster[id]) + suffix, MenuStyle.TEXT, 20))
	_roster_box.add_child(MenuStyle.label("%d/%d joueurs" % [roster.size(), NetConfig.MAX_PLAYERS]))
