class_name VoiceTextOverlay
extends CanvasLayer
## En partie : branche le micro sur l'écoute permanente (VoiceText) et affiche ce que dit le joueur local
## si l'option « Afficher ce que je dis » est active (Settings.voice_text_shown). En solo, ouvre aussi le
## micro (VoiceCapture sans envoi).

## Phrases terminées gardées à l'écran, effacées après ce silence (ms).
const HISTORY: int = 3
const CLEAR_MS: int = 8000

## Micro déjà ouvert par la partie en ligne (null en solo).
var capture: VoiceCapture

var _voice: VoiceText
var _panel: PanelContainer
var _title: Label
var _text: Label
var _done := PackedStringArray()
var _last_ms: int = 0


func _ready() -> void:
	layer = 6
	_build()
	_panel.visible = false
	Settings.ensure_loaded()
	_voice = VoiceText.shared(get_tree())
	_voice.text_received.connect(_on_text)
	if capture == null:
		capture = VoiceCapture.new()
		add_child(capture)
		capture.only_when_listening = true
	capture.captured.connect(_voice.push)


func _process(_delta: float) -> void:
	capture.listening = Settings.voice_text
	_panel.visible = Settings.voice_text and Settings.voice_text_shown
	if not _panel.visible:
		return
	_title.text = "Voix vers texte · " + (_voice.state if capture.ready_to_record() else "Steam non connecté : pas de micro")
	if _text.text != "" and Time.get_ticks_msec() - _last_ms > CLEAR_MS:
		_done.clear()
		_text.text = ""


func _on_text(_phrase: int, text: String, final: bool, _ms: int) -> void:
	_last_ms = Time.get_ticks_msec()
	var lines: PackedStringArray = _done.duplicate()
	if text != "":
		lines.append(text)
		if final:
			if lines.size() > HISTORY:
				lines.remove_at(0)
			_done = lines
	_text.text = " ".join(lines)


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
