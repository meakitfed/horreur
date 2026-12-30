class_name OptionsPanel
extends VBoxContainer
## Réglages : mode du micro, voix vers texte, volume général, volume des voix. Enregistrés à chaque changement.

signal closed


func _ready() -> void:
	Settings.ensure_loaded()
	add_theme_constant_override(&"separation", 12)
	add_child(MenuStyle.title("Options", 34))

	add_child(MenuStyle.label("Micro"))
	var mic := OptionButton.new()
	mic.add_item("Micro ouvert (Steam détecte la voix)", Settings.MicMode.OPEN)
	mic.add_item("Push-to-talk (maintenir V)", Settings.MicMode.PUSH_TO_TALK)
	mic.select(mic.get_item_index(Settings.mic_mode))
	mic.custom_minimum_size = Vector2(320.0, 38.0)
	mic.item_selected.connect(func(i: int) -> void:
		Settings.mic_mode = mic.get_item_id(i) as Settings.MicMode
		Settings.save_settings())
	add_child(mic)
	add_child(VoiceTextOption.new())

	add_child(MenuStyle.label("Volume général"))
	add_child(_slider(Settings.master_db, func(v: float) -> void:
		Settings.master_db = v
		Settings.save_settings()))
	add_child(MenuStyle.label("Volume des voix"))
	add_child(_slider(Settings.voice_db, func(v: float) -> void:
		Settings.voice_db = v
		Settings.save_settings()))

	add_child(MenuStyle.button("Retour", func() -> void: closed.emit()))


func _slider(value: float, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = -40.0
	s.max_value = 6.0
	s.step = 1.0
	s.value = value
	s.custom_minimum_size = Vector2(320.0, 24.0)
	s.value_changed.connect(on_change)
	return s
