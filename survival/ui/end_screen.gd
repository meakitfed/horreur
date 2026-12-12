class_name EndScreen
extends CanvasLayer
## Écran de fin (victoire / défaite), au style des menus (MenuStyle) : titre, jour atteint, bouton
## « Retour au menu » (quitte la partie réseau comme le menu pause). Caché jusqu'à show_result.

const MENU_SCENE := "res://menu/main_menu.tscn"
const TITLE_WON := "Vous avez survécu"
const TITLE_LOST := "Tous morts"
const SUB_WON := "%d jours sous le soleil mortel."
const SUB_LOST := "Fin au jour %d sur %d."
const BUTTON := "Retour au menu"

var title: Label
var subtitle: Label
var button: Button


func _init() -> void:
	name = &"EndScreen"
	layer = 40
	visible = false


func _ready() -> void:
	if title != null:
		return
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	MenuStyle.background(root, 0.82)
	var box: VBoxContainer = MenuStyle.column(root)
	box.add_theme_constant_override(&"separation", 18)
	title = MenuStyle.title("", 42)
	box.add_child(title)
	subtitle = MenuStyle.label("", MenuStyle.TEXT, 20)
	box.add_child(subtitle)
	button = MenuStyle.button(BUTTON, _quit_to_menu)
	box.add_child(button)


## Affiche l'issue de la partie et rend la souris.
func show_result(won: bool, day: int, days: int) -> void:
	if title == null:
		_ready()
	title.text = TITLE_WON if won else TITLE_LOST
	subtitle.text = SUB_WON % days if won else SUB_LOST % [day, days]
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not is_inside_tree():
		return
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if p.has_method(&"is_local_player") and bool(p.call(&"is_local_player")):
			p.set(&"input_enabled", false)
	button.grab_focus()


func _quit_to_menu() -> void:
	var net: Node = get_node_or_null(^"/root/Net")
	if net != null:
		net.call(&"leave", true)
	else:
		get_tree().change_scene_to_file(MENU_SCENE)
