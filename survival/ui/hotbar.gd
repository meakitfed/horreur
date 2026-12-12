class_name Hotbar
extends CanvasLayer
## Barre rapide du joueur local (bas de l'écran) : une petite case translucide par emplacement
## d'inventaire, la case en main cerclée, nom de l'objet en main au-dessus. Discrète : opacité de
## repos (tuning.hud_idle_alpha), pleine pendant tuning.hud_wake_seconds après un changement.
## Entrées (souris capturée, joueur actif) : slot_1..slot_8, slot_next, slot_prev (molette),
## drop (X), use_item (clic gauche). Les messages courts sont dans Notifications.

const SLOT_SIZE := Vector2(66.0, 46.0)
const BOTTOM_MARGIN := 18.0

var items: SurvivalItems
## Texte de chaque case (nom ×nombre) et nom de l'objet en main.
var slots: Array[Label] = []
var held_label: Label
var root: VBoxContainer
var _boxes: Array[Panel] = []
var _wake: float = 0.0


func _init(p_items: SurvivalItems = null) -> void:
	name = &"Hotbar"
	layer = HudStyle.LAYER
	items = p_items


func _ready() -> void:
	root = VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	root.offset_bottom = -BOTTOM_MARGIN
	root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.alignment = BoxContainer.ALIGNMENT_END
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	held_label = HudStyle.label(17, HudStyle.BRIGHT, HORIZONTAL_ALIGNMENT_CENTER)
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
		var num: Label = HudStyle.label(10, HudStyle.DIM)
		num.text = str(i + 1)
		num.position = Vector2(4.0, 1.0)
		box.add_child(num)
		var l: Label = HudStyle.label(11, HudStyle.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.clip_text = true
		box.add_child(l)
		_boxes.append(box)
		slots.append(l)
	if items != null:
		items.local_inventory_changed.connect(func(_inv: Inventory) -> void: refresh())
	refresh()


## Redessine les cases d'après l'inventaire local (et réveille la barre).
func refresh() -> void:
	var inv: Inventory = items.local_inventory() if items != null else null
	for i: int in slots.size():
		var s: ItemStack = inv.get_slot(i) if inv != null else null
		slots[i].text = s.label() if s != null else ""
		var selected: bool = inv != null and i == inv.selected
		var style: StyleBoxFlat = HudStyle.box(HudStyle.PANEL, HudStyle.BORDER, 1) if selected else HudStyle.box()
		_boxes[i].add_theme_stylebox_override(&"panel", style)
	var held: ItemStack = inv.selected_stack() if inv != null else null
	held_label.text = held.label() if held != null else ""
	_wake = _tuning().hud_wake_seconds


func _process(dt: float) -> void:
	if root == null:
		return
	_wake = maxf(_wake - dt, 0.0)
	var t: SurvivalTuning = _tuning()
	var target: float = 1.0 if _wake > 0.0 else t.hud_idle_alpha
	root.modulate.a = move_toward(root.modulate.a, target, dt * 2.0)
	root.visible = not _local_dead()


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


func _tuning() -> SurvivalTuning:
	return items.game.tuning if items != null and items.game != null else SurvivalRegistry.tuning()


func _local_dead() -> bool:
	return items != null and items.game != null and items.game.run != null and items.game.run.local_dead()


## Joueur local présent et actif, souris capturée (pas de menu ouvert).
func _active() -> bool:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	var p: CharacterBody3D = items.game.body_fx.player if items.game.body_fx != null else null
	return p != null and is_instance_valid(p) and bool(p.get(&"input_enabled"))
