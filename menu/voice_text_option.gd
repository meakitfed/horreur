class_name VoiceTextOption
extends VBoxContainer
## Options « Voix vers texte » : active l'écoute permanente (télécharge son modèle la première fois) et
## montre ou cache le texte reconnu.

var _toggle: CheckButton
var _shown: CheckButton
var _status: Label
var _model: SpeechModel


func _ready() -> void:
	_model = SpeechModel.shared(get_tree())
	_toggle = CheckButton.new()
	_toggle.text = "Voix vers texte (essai)"
	_toggle.button_pressed = Settings.voice_text
	_toggle.toggled.connect(_on_toggled)
	add_child(_toggle)
	_shown = CheckButton.new()
	_shown.text = "Afficher ce que je dis"
	_shown.button_pressed = Settings.voice_text_shown
	_shown.toggled.connect(func(on: bool) -> void:
		Settings.voice_text_shown = on
		Settings.save_settings())
	add_child(_shown)
	_status = MenuStyle.label("", MenuStyle.DIM, 14)
	add_child(_status)
	_model.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if _model.downloading:
		_refresh()


func _on_toggled(on: bool) -> void:
	Settings.voice_text = on
	Settings.save_settings()
	if on and not SpeechModel.installed():
		_model.download()
	elif not on:
		_model.cancel()
	_refresh()


func _refresh() -> void:
	var installed: bool = SpeechModel.installed()
	_shown.disabled = not Settings.voice_text
	_status.add_theme_color_override(&"font_color", MenuStyle.ERROR if _model.error != "" else MenuStyle.DIM)
	if not SpeechEngine.available():
		_toggle.disabled = true
		_status.text = "Moteur absent de cette version du jeu."
	elif _model.downloading:
		_status.text = "Téléchargement du modèle : %d %%" % int(_model.progress() * 100.0)
	elif _model.error != "":
		_status.text = _model.error + ". Désactive puis réactive pour réessayer."
	elif installed:
		_status.text = "Écoute en permanence pendant la partie, même en push-to-talk. Le texte reste sur ton PC."
	elif Settings.voice_text:
		_status.text = "Modèle absent : désactive puis réactive pour le télécharger (640 Mo)."
	else:
		_status.text = "Télécharge 640 Mo la première fois. Tout se passe ensuite sur ton PC."
