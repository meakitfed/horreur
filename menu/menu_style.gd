class_name MenuStyle
extends RefCounted
## Fabrique des éléments d'interface des menus (style commun : sombre, sobre).

const TEXT: Color = Color(0.86, 0.85, 0.82)
const DIM: Color = Color(0.55, 0.55, 0.55)
const ERROR: Color = Color(0.9, 0.45, 0.4)


static func title(text: String, size: int = 46) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func label(text: String, color: Color = DIM, size: int = 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320.0, 42.0)
	b.add_theme_font_size_override(&"font_size", 18)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(on_press)
	return b


## Colonne centrée à l'écran.
static func column(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	box.custom_minimum_size = Vector2(420.0, 0.0)
	center.add_child(box)
	return box


static func background(parent: Control, alpha: float = 1.0) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.025, 0.03, alpha)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(bg)
