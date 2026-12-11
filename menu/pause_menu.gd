extends CanvasLayer
## Menu de pause (Échap) pendant la partie. Le jeu continue (multijoueur) : seul le joueur local
## est figé (input_enabled) et la souris libérée.

var _root: Control
var _box: VBoxContainer


func _ready() -> void:
	layer = 50
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	MenuStyle.background(_root, 0.75)
	_root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if _root.visible:
			close()
		else:
			open()


func is_open() -> bool:
	return _root.visible


func open() -> void:
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_player_input(false)
	_show_main()


func close() -> void:
	_root.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_player_input(true)


func _page() -> VBoxContainer:
	for c: Node in _root.get_children():
		if c is CenterContainer:
			c.queue_free()
	_box = MenuStyle.column(_root)
	return _box


func _show_main() -> void:
	var box: VBoxContainer = _page()
	box.add_child(MenuStyle.title("Pause", 40))
	var resume := MenuStyle.button("Reprendre", close)
	box.add_child(resume)
	box.add_child(MenuStyle.button("Options", _show_options))
	box.add_child(MenuStyle.button("Quitter vers le menu", _quit_to_menu))
	resume.grab_focus.call_deferred()


func _show_options() -> void:
	var box: VBoxContainer = _page()
	var panel := OptionsPanel.new()
	panel.closed.connect(_show_main)
	box.add_child(panel)


func _quit_to_menu() -> void:
	var net: Node = get_node_or_null(^"/root/Net")
	if net != null:
		net.call(&"leave", true)
	else:
		get_tree().change_scene_to_file("res://menu/main_menu.tscn")


func _set_player_input(enabled: bool) -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if p.has_method(&"is_local_player") and bool(p.call(&"is_local_player")):
			p.set(&"input_enabled", enabled)
