class_name VoiceTextOverlay
extends CanvasLayer
## Affiche en direct ce que dit le joueur local (SpeechEngine) quand l'option « Voix vers texte » est
## active (Settings.voice_text) ; Y la bascule (pas F8 : l'éditeur Godot arrête le jeu avec). En solo, ouvre aussi le micro (VoiceCapture sans envoi).
## Pour réagir à ce qui est dit : se brancher sur le signal phrase_said.

## Phrase terminée du joueur local.
signal phrase_said(text: String)

const KEY := KEY_Y
## Phrases terminées gardées à l'écran.
const HISTORY: int = 3

## Micro déjà ouvert par la partie en ligne (null en solo).
var capture: VoiceCapture
var engine: SpeechEngine

var _own_capture: VoiceCapture
var _open: bool = false
## Option active, mais modèle pas encore téléchargé.
var _waiting_model: bool = false
var _panel: PanelContainer
var _title: Label
var _text: Label
var _done := PackedStringArray()


func _ready() -> void:
	layer = 6
	_build()
	_panel.visible = false
	Settings.ensure_loaded()


func _process(_delta: float) -> void:
	# Option changée (menu ou Y), ou modèle qui vient de finir de se télécharger.
	if Settings.voice_text != _open:
		if Settings.voice_text:
			open()
		else:
			close()
	elif _open and engine == null and _waiting_model and SpeechModel.installed():
		_start_engine()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY:
		Settings.voice_text = not Settings.voice_text
		Settings.save_settings()
		get_viewport().set_input_as_handled()


func open() -> void:
	_open = true
	_panel.visible = true
	_done.clear()
	_text.text = ""
	_start_engine()


func close() -> void:
	_open = false
	_waiting_model = false
	_panel.visible = false
	_stop_engine()


func _start_engine() -> void:
	_waiting_model = not SpeechModel.installed()
	if _waiting_model:
		_title.text = "Voix vers texte · modèle à télécharger dans les options"
		return
	_title.text = "Voix vers texte · chargement…"
	engine = SpeechEngine.new()
	engine.ready_to_listen.connect(func() -> void: _title.text = "Voix vers texte · prêt")
	engine.text_received.connect(_on_text)
	engine.failed.connect(_on_failed)
	add_child(engine)
	var error: String = engine.start()
	if error != "":
		_on_failed(error)
		return
	var source: VoiceCapture = capture
	if source == null:
		_own_capture = VoiceCapture.new()
		add_child(_own_capture)
		source = _own_capture
		if not source.ready_to_record():
			_on_failed("Steam non connecté : pas de micro")
			return
	source.captured.connect(engine.push_compressed)


func _stop_engine() -> void:
	if engine != null:
		engine.queue_free()
		engine = null
	if _own_capture != null:
		_own_capture.queue_free()
		_own_capture = null


func _on_failed(message: String) -> void:
	_title.text = "Voix vers texte · " + message
	_stop_engine()


func _on_text(_phrase: int, text: String, final: bool, ms: int) -> void:
	_title.text = "Voix vers texte · %d ms" % ms
	var lines: PackedStringArray = _done.duplicate()
	if text != "":
		lines.append(text if final else "› " + text)
		if final:
			if lines.size() > HISTORY:
				lines.remove_at(0)
			_done = lines
			phrase_said.emit(text)
	_text.text = "\n".join(lines)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 24)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	style.set_content_margin_all(14.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	_panel.add_child(column)
	_title = _label(column, 16, Color(0.6, 0.85, 1.0))
	_text = _label(column, 24, Color.WHITE)


func _label(parent: Node, size: int, color: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	parent.add_child(label)
	return label
