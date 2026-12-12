class_name InventoryScreen
extends CanvasLayer
## Inventaire du joueur local (Tab) : panneau translucide au centre (le monde et les effets de vue
## restent visibles autour), cases, détail de l'objet, actions — toutes des demandes à l'hôte.
## Clavier : flèches / ZQSD déplacent le curseur, 1-8 y sautent, Entrée = utiliser (ou prendre en
## main), C = combiner / ranger (puis choisir l'autre case, Entrée), X = lâcher, Tab ou Échap ferme
## (Échap annule d'abord un « combiner »). Souris : clic = choisir, double-clic = Entrée, boutons.
## Ouvert : souris rendue, joueur figé ; fermé : souris recapturée (sauf mort / fin de partie).
## Ne s'ouvre pas par-dessus le menu pause (souris non capturée) et le bloque tant qu'il est ouvert.

const COLUMNS := 4
const SLOT_SIZE := Vector2(96.0, 64.0)
const TITLE := "Inventaire"
const B_USE := "Utiliser"
const B_HOLD := "Prendre en main"
const B_COMBINE := "Combiner / ranger"
const B_DROP := "Lâcher"
const HINT := "Entrée : %s · C : combiner / ranger · %s : lâcher · Tab : fermer"
const HINT_COMBINE := "Combiner %s avec… (choisir une case, Entrée · Échap : annuler)"
const MSG_PUT_DOWN := "Posez d'abord %s au sol (%s) pour %s"

var game: SurvivalGame
var cursor: int = 0
## Case de départ d'un « combiner / ranger » en cours (-1 : aucun).
var combining: int = -1
var panel: PanelContainer
var slot_buttons: Array[Button] = []
var detail_title: Label
var detail_body: Label
var hint: Label
var use_button: Button
var drop_button: Button
var combine_button: Button


func _init(p_game: SurvivalGame = null) -> void:
	name = &"InventoryScreen"
	layer = HudStyle.LAYER_INVENTORY
	game = p_game
	visible = false


func _ready() -> void:
	if panel != null:
		return
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", HudStyle.box(HudStyle.PANEL_DARK, Color(1, 1, 1, 0.08), 1))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 10)
	panel.add_child(col)
	col.add_child(HudStyle.label(18, HudStyle.BRIGHT))
	(col.get_child(0) as Label).text = TITLE
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	col.add_child(row)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", 4)
	grid.add_theme_constant_override(&"v_separation", 4)
	row.add_child(grid)
	for i: int in _size():
		var b := Button.new()
		b.custom_minimum_size = SLOT_SIZE
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override(&"font_size", 12)
		b.pressed.connect(_on_slot_pressed.bind(i))
		b.gui_input.connect(_on_slot_input.bind(i))
		grid.add_child(b)
		slot_buttons.append(b)
	row.add_child(_detail_column())
	hint = HudStyle.label(12, HudStyle.DIM)
	col.add_child(hint)
	if game != null and game.items != null:
		game.items.local_inventory_changed.connect(func(_inv: Inventory) -> void: refresh())
	refresh()


func _detail_column() -> VBoxContainer:
	var det := VBoxContainer.new()
	det.custom_minimum_size = Vector2(260.0, 0.0)
	det.add_theme_constant_override(&"separation", 6)
	detail_title = HudStyle.label(17, HudStyle.BRIGHT)
	det.add_child(detail_title)
	detail_body = HudStyle.label(13, HudStyle.TEXT)
	detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_body.custom_minimum_size = Vector2(260.0, 90.0)
	det.add_child(detail_body)
	use_button = _button(B_USE, activate)
	det.add_child(use_button)
	combine_button = _button(B_COMBINE, begin_combine)
	det.add_child(combine_button)
	drop_button = _button(B_DROP, drop)
	det.add_child(drop_button)
	return det


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 14)
	b.pressed.connect(cb)
	return b


func _inv() -> Inventory:
	return game.items.local_inventory() if game != null and game.items != null else null


func _size() -> int:
	return game.tuning.inventory_slots if game != null and game.tuning != null else 8


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	var inv: Inventory = _inv()
	cursor = inv.selected if inv != null else 0
	combining = -1
	visible = true
	refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_player_input(false)


func close() -> void:
	if not visible:
		return
	visible = false
	combining = -1
	var ended: bool = game != null and game.run != null and (game.run.is_over or game.run.local_dead())
	if not ended:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_set_player_input(true)


func _set_player_input(on: bool) -> void:
	var p: CharacterBody3D = game.body_fx.player if game != null and game.body_fx != null else null
	if p != null and is_instance_valid(p):
		p.set(&"input_enabled", on)


## Peut-on ouvrir : joueur local actif, souris capturée (pas de menu), vivant, partie en cours.
func can_open() -> bool:
	if game == null or game.body_fx == null or game.body_fx.player == null:
		return false
	if game.run != null and (game.run.is_over or game.run.local_dead()):
		return false
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and bool(game.body_fx.player.get(&"input_enabled"))


# --------------------------------------------------------------------------- actions

func move_cursor(dx: int, dy: int) -> void:
	var n: int = _size()
	var c: int = cursor % COLUMNS + dx
	var r: int = cursor / COLUMNS + dy
	var rows: int = ceili(float(n) / COLUMNS)
	c = posmod(c, COLUMNS)
	r = posmod(r, rows)
	cursor = mini(r * COLUMNS + c, n - 1)
	refresh()


## Entrée : termine un « combiner », sinon utilise l'objet (ou le prend en main).
func activate() -> void:
	if combining >= 0:
		finish_combine(cursor)
		return
	var inv: Inventory = _inv()
	var s: ItemStack = inv.get_slot(cursor) if inv != null else null
	if s == null:
		return
	game.items.select(cursor)
	if SurvivalFood.is_consumable(s.def()):
		game.items.request_use(cursor)
	refresh()


func begin_combine() -> void:
	var inv: Inventory = _inv()
	if combining >= 0:
		finish_combine(cursor)
	elif inv != null and inv.get_slot(cursor) != null:
		combining = cursor
		refresh()


## Combine la case de départ avec `to` : recette (l'une sert d'outil à l'autre), sinon rangement.
func finish_combine(to: int) -> void:
	var from: int = combining
	combining = -1
	var inv: Inventory = _inv()
	if inv == null or from < 0 or from == to:
		refresh()
		return
	var a: ItemStack = inv.get_slot(from)
	var b: ItemStack = inv.get_slot(to)
	var pair: Array = _recipe_pair(from, to, a, b)
	if pair.is_empty():
		game.items.request_move(from, to)
	else:
		var r: ItemRecipe = pair[0]
		if r.in_inventory:
			game.sync.request(&"combine", [pair[1], pair[2]])
		else:
			var tool: ItemStack = inv.get_slot(int(pair[1]))
			game.items.message.emit(MSG_PUT_DOWN % [tool.label(), HudStyle.key(&"drop"), r.prompt.to_lower()])
	refresh()


## [recette, emplacement de l'outil, emplacement de l'objet] si l'un sert d'outil à l'autre.
func _recipe_pair(from: int, to: int, a: ItemStack, b: ItemStack) -> Array:
	if a == null or b == null or game.recipes == null:
		return []
	var r: ItemRecipe = game.recipes.find(a, b)
	if r != null:
		return [r, from, to]
	r = game.recipes.find(b, a)
	return [r, to, from] if r != null else []


func drop() -> void:
	var inv: Inventory = _inv()
	if inv != null and inv.get_slot(cursor) != null:
		game.items.request_drop(cursor)


# --------------------------------------------------------------------------- affichage

## Redessine cases et détail.
func refresh() -> void:
	if panel == null:
		return
	var inv: Inventory = _inv()
	for i: int in slot_buttons.size():
		var s: ItemStack = inv.get_slot(i) if inv != null else null
		var b: Button = slot_buttons[i]
		b.text = "%d\n%s" % [i + 1, s.label() if s != null else ""]
		var border: Color = HudStyle.BORDER if i == cursor else (HudStyle.WARM if i == combining else Color(1, 1, 1, 0.06))
		var bg: Color = Color(0.12, 0.11, 0.09, 0.8) if inv != null and i == inv.selected else HudStyle.PANEL
		for st: StringName in [&"normal", &"hover", &"pressed"]:
			b.add_theme_stylebox_override(st, HudStyle.box(bg, border, 2 if i == cursor or i == combining else 1))
	var cur: ItemStack = inv.get_slot(cursor) if inv != null else null
	detail_title.text = ItemDetails.title(cur)
	detail_body.text = "\n".join(ItemDetails.lines(cur, game.tuning if game != null else null))
	var usable: bool = cur != null and SurvivalFood.is_consumable(cur.def())
	use_button.text = B_USE if usable else B_HOLD
	use_button.disabled = cur == null and combining < 0
	drop_button.disabled = cur == null
	combine_button.disabled = cur == null and combining < 0
	if combining >= 0 and inv != null and inv.get_slot(combining) != null:
		hint.text = HINT_COMBINE % inv.get_slot(combining).label()
	else:
		hint.text = HINT % [B_USE.to_lower() if usable else B_HOLD.to_lower(), HudStyle.key(&"drop")]


## Texte des cases (tests).
func slot_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for b: Button in slot_buttons:
		out.append(b.text)
	return out


# --------------------------------------------------------------------------- entrées

func _process(_dt: float) -> void:
	if visible and game != null and game.run != null and (game.run.is_over or game.run.local_dead()):
		close()


func _on_slot_pressed(i: int) -> void:
	if combining >= 0:
		cursor = i
		finish_combine(i)
	else:
		cursor = i
		refresh()


func _on_slot_input(event: InputEvent, i: int) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT and combining < 0:
		cursor = i
		activate()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	if not visible:
		if event.is_action_pressed(&"inventory") and can_open():
			open()
			get_viewport().set_input_as_handled()
		return
	handle_key(event)
	get_viewport().set_input_as_handled()


## Touche reçue inventaire ouvert (publique pour les tests).
func handle_key(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory"):
		close()
	elif event.is_action_pressed(&"ui_cancel"):
		if combining >= 0:
			combining = -1
			refresh()
		else:
			close()
	elif event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_left"):
		move_cursor(-1, 0)
	elif event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_right"):
		move_cursor(1, 0)
	elif event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_forward"):
		move_cursor(0, -1)
	elif event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_back"):
		move_cursor(0, 1)
	elif event.is_action_pressed(&"ui_accept"):
		activate()
	elif event.is_action_pressed(&"drop"):
		drop()
	elif event.is_action_pressed(&"combine"):
		begin_combine()
	else:
		for i: int in mini(_size(), 9):
			if event.is_action_pressed(StringName("slot_%d" % (i + 1))):
				cursor = i
				if combining >= 0:
					finish_combine(i)
				refresh()
				return
