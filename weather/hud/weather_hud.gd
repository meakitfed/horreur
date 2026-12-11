class_name WeatherHUD
extends CanvasLayer
## HUD de réglage de la météo (debug), basculé par l'action « weather_hud » (F1).
## Choix du preset, un réglage par variable de WeatherPreset (généré depuis ses @export :
## rien à faire ici pour une nouvelle variable), éclair à la demande, copie des valeurs dans le
## presse-papiers, sauvegarde du preset réglé dans weather/presets/user/.
## La souris est libérée tant que le HUD est ouvert.

const PANEL_WIDTH: float = 420.0

var weather: WeatherController

var _root := Control.new()
var _preset_list := OptionButton.new()
var _status := Label.new()
var _info := Label.new()
var _name_edit := LineEdit.new()
var _transition := HSlider.new()
## Réglage de chaque variable : nom -> contrôle (HSlider, ColorPickerButton ou LineEdit).
var _editors: Dictionary[StringName, Control] = {}
var _value_labels: Dictionary[StringName, Label] = {}
var _presets: Array[WeatherPreset] = []
var _mouse_before: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 90
	visible = false
	_build()
	if weather != null:
		weather.preset_changed.connect(_on_preset_changed)
		_refresh_presets()
		_refresh_values()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"weather_hud") and not event.is_echo():
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible or weather == null:
		return
	var wet: Variant = weather.get_global(&"weather_wetness")
	var pud: Variant = weather.get_global(&"weather_puddles")
	var wind: float = Vector2(weather.wind.x, weather.wind.z).length()
	_info.text = "%s · sol mouillé %.2f · flaques %.2f · vent %.1f m/s%s" % [
		weather.state.display_name,
		wet if wet != null else 0.0,
		pud if pud != null else 0.0,
		wind,
		"  (transition…)" if weather.is_transitioning() else "",
	]


## Ouvre ou ferme le HUD (souris libérée quand il est ouvert).
func toggle() -> void:
	visible = not visible
	if visible:
		_mouse_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_presets()
		_refresh_values()
	else:
		_root.get_viewport().gui_release_focus()
		Input.mouse_mode = _mouse_before


func _build() -> void:
	# Fond plein écran transparent : un clic hors du panneau ne recapture pas la souris.
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_WIDTH - 12.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.offset_bottom = -12.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.88)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10.0)
	panel.add_theme_stylebox_override(&"panel", style)
	_root.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 4)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Météo  (F1 pour fermer)"
	title.add_theme_font_size_override(&"font_size", 18)
	box.add_child(title)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.modulate = Color(1, 1, 1, 0.7)
	box.add_child(_info)

	box.add_child(_row("Preset", _preset_list))
	_preset_list.item_selected.connect(_on_preset_selected)
	_preset_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_transition.min_value = 0.0
	_transition.max_value = 60.0
	_transition.step = 0.5
	_transition.value = weather.transition_time if weather != null else 8.0
	_transition.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tr_label := Label.new()
	tr_label.custom_minimum_size.x = 48.0
	tr_label.text = "%.1f s" % _transition.value
	_transition.value_changed.connect(func(v: float) -> void:
		tr_label.text = "%.1f s" % v
		if weather != null:
			weather.transition_time = v)
	var tr_row: HBoxContainer = _row("Transition", _transition)
	tr_row.add_child(tr_label)
	box.add_child(tr_row)

	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_add_button(buttons, "Éclair", func() -> void:
		if weather != null:
			weather.strike_lightning())
	_add_button(buttons, "Copier les valeurs", _copy_values)
	_add_button(buttons, "Réinitialiser", func() -> void:
		_on_preset_selected(_preset_list.selected))

	_name_edit.placeholder_text = "nom du preset"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var save_row: HBoxContainer = _row("Sauver", _name_edit)
	_add_button(save_row, "Sauvegarder .tres", _save)
	box.add_child(save_row)
	_status.modulate = Color(0.7, 0.9, 0.7)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)

	# Un réglage par variable du preset, groupés comme dans l'inspecteur.
	for prop: Dictionary in WeatherPreset.new().tunable_properties(true):
		var usage: int = prop["usage"]
		var key: StringName = prop["name"]
		if usage & PROPERTY_USAGE_GROUP:
			var header := Label.new()
			header.text = String(key)
			header.add_theme_font_size_override(&"font_size", 15)
			header.modulate = Color(0.75, 0.85, 1.0)
			box.add_child(HSeparator.new())
			box.add_child(header)
			continue
		var editor: Control = _make_editor(prop)
		if editor != null:
			_editors[key] = editor
			var row: HBoxContainer = _row(String(key).capitalize(), editor)
			if _value_labels.has(key):
				row.add_child(_value_labels[key])
			box.add_child(row)


func _make_editor(prop: Dictionary) -> Control:
	var key: StringName = prop["name"]
	var type: int = prop["type"]
	match type:
		TYPE_FLOAT:
			var slider := HSlider.new()
			var hint: PackedStringArray = String(prop["hint_string"]).split(",")
			slider.min_value = float(hint[0]) if hint.size() > 0 and prop["hint"] == PROPERTY_HINT_RANGE else 0.0
			slider.max_value = float(hint[1]) if hint.size() > 1 and prop["hint"] == PROPERTY_HINT_RANGE else 1.0
			slider.step = float(hint[2]) if hint.size() > 2 and prop["hint"] == PROPERTY_HINT_RANGE else 0.001
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var label := Label.new()
			label.custom_minimum_size.x = 48.0
			_value_labels[key] = label
			slider.value_changed.connect(func(v: float) -> void:
				label.text = _fmt(v)
				if weather != null:
					weather.target.set(key, v))
			return slider
		TYPE_COLOR:
			var picker := ColorPickerButton.new()
			picker.custom_minimum_size = Vector2(80.0, 22.0)
			picker.edit_alpha = false
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			picker.color_changed.connect(func(c: Color) -> void:
				if weather != null:
					weather.target.set(key, c))
			return picker
		TYPE_STRING:
			var edit := LineEdit.new()
			edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			edit.text_changed.connect(func(t: String) -> void:
				if weather != null:
					weather.target.set(key, t))
			return edit
	return null


func _row(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 150.0
	label.clip_text = true
	label.add_theme_font_size_override(&"font_size", 13)
	row.add_child(label)
	row.add_child(control)
	return row


func _add_button(parent: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)


func _fmt(v: float) -> String:
	return ("%.3f" % v) if absf(v) < 1.0 else ("%.2f" % v) if absf(v) < 100.0 else ("%.0f" % v)


func _refresh_presets() -> void:
	if weather == null:
		return
	_presets = weather.presets()
	_preset_list.clear()
	var selected: int = -1
	for i: int in _presets.size():
		var p: WeatherPreset = _presets[i]
		var label: String = p.display_name
		if p.resource_path.begins_with(WeatherController.USER_PRESET_DIR) or p.resource_path.begins_with(WeatherController.USER_PRESET_FALLBACK_DIR):
			label += "  (utilisateur)"
		_preset_list.add_item(label, i)
		if p.display_name == weather.target.display_name and selected < 0:
			selected = i
	_preset_list.select(selected)


## Recopie les valeurs du preset visé dans les réglages (sans les renvoyer au contrôleur).
func _refresh_values() -> void:
	if weather == null:
		return
	for key: StringName in _editors:
		var editor: Control = _editors[key]
		var value: Variant = weather.target.get(key)
		if editor is HSlider:
			(editor as HSlider).set_value_no_signal(value)
			_value_labels[key].text = _fmt(value)
		elif editor is ColorPickerButton:
			(editor as ColorPickerButton).color = value
		elif editor is LineEdit:
			(editor as LineEdit).text = value
	_name_edit.text = weather.target.display_name


func _on_preset_selected(index: int) -> void:
	if weather == null or index < 0 or index >= _presets.size():
		return
	weather.set_preset(_presets[index], _transition.value)


func _on_preset_changed(_preset: WeatherPreset) -> void:
	_refresh_values()


func _copy_values() -> void:
	if weather == null:
		return
	DisplayServer.clipboard_set(weather.target.to_text())
	_status.text = "Valeurs copiées dans le presse-papiers."


func _save() -> void:
	if weather == null:
		return
	var file: String = _name_edit.text.strip_edges()
	if file.is_empty():
		file = weather.target.display_name
	weather.target.display_name = file
	var path: String = weather.save_target(file)
	_status.text = ("Sauvegardé : " + path) if not path.is_empty() else "Échec de la sauvegarde."
	_refresh_presets()
