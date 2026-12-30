class_name SpeechLine
extends CanvasLayer
## Petite ligne de saisie du joueur local, en bas de l'écran (style HudStyle), puis rappel bref de ce
## qu'il vient de taper. Entrée valide, Échap annule. Ne connaît ni le joueur ni le réseau.

signal submitted(text: String)
signal cancelled

const WIDTH: float = 420.0
## Au-dessus de la barre rapide et des notifications.
const BOTTOM_OFFSET: float = 190.0
const HINT := "Dire…"

var edit: LineEdit
var echo: Label

var _tuning: SpeechTuning
var _echo_left: float = 0.0


func _init(tuning: SpeechTuning = null) -> void:
	name = &"SpeechLine"
	layer = HudStyle.LAYER_INVENTORY
	_tuning = tuning if tuning != null else SpeechBus.TUNING


func _ready() -> void:
	edit = LineEdit.new()
	edit.max_length = _tuning.max_chars
	edit.placeholder_text = HINT
	edit.context_menu_enabled = false
	edit.custom_minimum_size.x = WIDTH
	edit.add_theme_font_size_override(&"font_size", 17)
	edit.add_theme_color_override(&"font_color", HudStyle.BRIGHT)
	edit.add_theme_color_override(&"font_placeholder_color", HudStyle.DIM)
	edit.add_theme_stylebox_override(&"normal", HudStyle.box(HudStyle.PANEL_DARK, Color(1, 1, 1, 0.08), 1))
	edit.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	_place(edit)
	edit.visible = false
	echo = HudStyle.label(17, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_place(echo)
	echo.visible = false


func is_open() -> bool:
	return edit != null and edit.visible


func open() -> void:
	edit.clear()
	edit.visible = true
	echo.visible = false
	edit.grab_focus()
	edit.edit()  # Une flèche tenue (il marche) empêche le focus seul d'ouvrir la saisie.


func close() -> void:
	edit.release_focus()
	edit.visible = false


## Rappelle brièvement la phrase tapée.
func show_echo(text: String) -> void:
	echo.text = "« %s »" % text
	echo.modulate.a = 1.0
	echo.visible = true
	_echo_left = _tuning.echo_seconds


func _process(delta: float) -> void:
	if not echo.visible:
		return
	_echo_left -= delta
	echo.modulate.a = clampf(_echo_left / maxf(_tuning.echo_fade_seconds, 0.01), 0.0, 1.0)
	echo.visible = _echo_left > 0.0


## Avant tout le monde : Échap ne doit pas ouvrir la pause, ni Entrée ou Tab agir sur le jeu.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not is_open():
		return
	Input.action_release(&"push_to_talk")  # Lue en continu par le micro : taper un « v » l'ouvrirait.
	if not key.pressed:
		return
	if key.is_action(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif key.is_action(&"speak"):
		get_viewport().set_input_as_handled()
		if not key.echo:
			submitted.emit(edit.text)
	elif key.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()


## Ce que la saisie n'a pas pris (Ctrl+G, F6, flèches…) ne doit pas atteindre le jeu.
func _shortcut_input(event: InputEvent) -> void:
	if event is InputEventKey and is_open():
		get_viewport().set_input_as_handled()


func _place(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	c.offset_bottom = -BOTTOM_OFFSET
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(c)
