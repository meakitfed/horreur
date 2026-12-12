class_name Hotbar
extends CanvasLayer
## Barre rapide minimale du joueur local : un case par emplacement d'inventaire (touches 1-8,
## molette), nom de l'objet en main, messages courts. Entrées : slot_1..slot_8, slot_next,
## slot_prev, drop (X), use_item (clic gauche) ; seulement souris capturée et joueur actif.

const SLOT_SIZE := Vector2(64.0, 52.0)
const MESSAGE_SECONDS := 2.0
const COLOR_EMPTY := Color(0.05, 0.05, 0.06, 0.55)
const COLOR_SELECTED := Color(0.75, 0.7, 0.55, 0.85)

var items: SurvivalItems
var slots: Array[Label] = []
var held_label: Label
var message_label: Label
var _boxes: Array[Panel] = []
var _message_left: float = 0.0


func _init(p_items: SurvivalItems = null) -> void:
	name = &"Hotbar"
	layer = 5
	items = p_items


func _ready() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 18)
	root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.alignment = BoxContainer.ALIGNMENT_END
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	message_label = _label(16)
	root.add_child(message_label)
	held_label = _label(18)
	root.add_child(held_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	var n: int = items.game.tuning.inventory_slots if items != null else 8
	for i: int in n:
		var box := Panel.new()
		box.custom_minimum_size = SLOT_SIZE
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(box)
		var l := _label(12)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
		_boxes.append(box)
		slots.append(l)
	if items != null:
		items.local_inventory_changed.connect(func(_inv: Inventory) -> void: refresh())
		items.message.connect(show_message)
	refresh()


func _label(font_size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_outline_color", Color.BLACK)
	l.add_theme_constant_override(&"outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Redessine les cases d'après l'inventaire local.
func refresh() -> void:
	var inv: Inventory = items.local_inventory() if items != null else null
	for i: int in slots.size():
		var s: ItemStack = inv.get_slot(i) if inv != null else null
		slots[i].text = "%d\n%s" % [i + 1, s.label() if s != null else ""]
		var style := StyleBoxFlat.new()
		var selected: bool = inv != null and i == inv.selected
		style.bg_color = COLOR_SELECTED if selected else COLOR_EMPTY
		style.set_corner_radius_all(4)
		_boxes[i].add_theme_stylebox_override(&"panel", style)
	var held: ItemStack = inv.selected_stack() if inv != null else null
	held_label.text = held.label() if held != null else ""


func show_message(text: String) -> void:
	message_label.text = text
	_message_left = MESSAGE_SECONDS


func _process(dt: float) -> void:
	if _message_left > 0.0:
		_message_left -= dt
		if _message_left <= 0.0:
			message_label.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if items == null or not _active() or not event.is_pressed() or event.is_echo():
		return
	var inv: Inventory = items.local_inventory()
	for i: int in mini(inv.size(), 9):
		if event.is_action_pressed(StringName("slot_%d" % (i + 1))):
			items.select(i)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"slot_next"):
		items.select(inv.selected + 1)
	elif event.is_action_pressed(&"slot_prev"):
		items.select(inv.selected - 1)
	elif event.is_action_pressed(&"drop"):
		items.request_drop(inv.selected)
	elif event.is_action_pressed(&"use_item"):
		items.request_use(inv.selected)
	else:
		return
	get_viewport().set_input_as_handled()


## Joueur local présent et actif, souris capturée (pas de menu ouvert).
func _active() -> bool:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	var p: CharacterBody3D = items.game.body_fx.player if items.game.body_fx != null else null
	return p != null and is_instance_valid(p) and bool(p.get(&"input_enabled"))
