class_name VoiceTextOverlay
extends CanvasLayer
## Debug (éditeur seulement) : F8 affiche en direct ce que dit le joueur local, transcrit par les deux
## moteurs de VoiceTextService, côte à côte. En solo, ouvre aussi le micro (VoiceCapture sans envoi).

const KEY := KEY_F8
const ENGINES: Dictionary[StringName, String] = {&"parakeet": "Parakeet", &"whisper": "Whisper"}
## Phrases terminées gardées à l'écran.
const HISTORY: int = 4

## Micro déjà ouvert par la partie en ligne (null en solo).
var capture: VoiceCapture
var service: VoiceTextService

var _own_capture: VoiceCapture
var _panel: PanelContainer
var _titles: Dictionary[StringName, Label] = {}
var _texts: Dictionary[StringName, Label] = {}
var _done: Dictionary[StringName, PackedStringArray] = {}


func _ready() -> void:
	layer = 6
	_build()
	_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY:
		if service == null:
			open()
		else:
			close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_panel.visible = true
	for id: StringName in ENGINES:
		_done[id] = PackedStringArray()
		_titles[id].text = "%s · chargement…" % ENGINES[id]
		_texts[id].text = ""
	service = VoiceTextService.new()
	service.engine_state.connect(_on_state)
	service.text_received.connect(_on_text)
	service.stopped.connect(func() -> void: _all_titles("service arrêté"))
	add_child(service)
	var error: String = service.start()
	if error != "":
		_all_titles(error)
		return
	var source: VoiceCapture = capture
	if source == null:
		_own_capture = VoiceCapture.new()
		add_child(_own_capture)
		source = _own_capture
		if not source.ready_to_record():
			_all_titles("Steam non connecté : pas de micro")
	source.captured.connect(service.push_compressed)


func close() -> void:
	_panel.visible = false
	if service != null:
		service.queue_free()
		service = null
	if _own_capture != null:
		_own_capture.queue_free()
		_own_capture = null


func _on_state(engine: StringName, state: String, info: String) -> void:
	if _titles.has(engine):
		_titles[engine].text = "%s · %s (%s)" % [ENGINES[engine], state, info]


func _on_text(engine: StringName, _phrase: int, text: String, final: bool, ms: int) -> void:
	if not _texts.has(engine):
		return
	_titles[engine].text = "%s · %d ms" % [ENGINES[engine], ms]
	var lines: PackedStringArray = _done[engine].duplicate()
	if final:
		if text != "":
			_done[engine].append(text)
			if _done[engine].size() > HISTORY:
				_done[engine].remove_at(0)
		lines = _done[engine]
	elif text != "":
		lines.append("› " + text)
	_texts[engine].text = "\n".join(lines)


func _all_titles(state: String) -> void:
	for id: StringName in ENGINES:
		_titles[id].text = "%s · %s" % [ENGINES[id], state]


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	style.set_content_margin_all(14.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 32)
	_panel.add_child(row)
	for id: StringName in ENGINES:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		_titles[id] = _label(column, 16, Color(0.6, 0.85, 1.0))
		_texts[id] = _label(column, 24, Color.WHITE)
		_texts[id].custom_minimum_size.y = 170.0


func _label(parent: Node, size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label
