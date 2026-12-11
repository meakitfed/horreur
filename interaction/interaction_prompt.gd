class_name InteractionPrompt
extends CanvasLayer
## Invite discrète au centre bas de l'écran : touche de l'action « interact » (selon la disposition
## du clavier) et verbe de l'objet visé, en fondu.

const FADE_SPEED := 6.0

var label: Label
var _alpha: float = 0.0
var _shown: bool = false
var _verb: String = ""


func _ready() -> void:
	layer = 5
	label = Label.new()
	label.name = "Prompt"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	label.offset_top = -170.0
	label.offset_bottom = -140.0
	label.offset_left = -200.0
	label.offset_right = 200.0
	label.add_theme_font_size_override(&"font_size", 17)
	label.add_theme_color_override(&"font_color", Color(0.82, 0.8, 0.74))
	label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	label.add_theme_constant_override(&"shadow_offset_x", 1)
	label.add_theme_constant_override(&"shadow_offset_y", 1)
	label.modulate.a = 0.0
	add_child(label)


func show_for(verb: String) -> void:
	if verb != _verb:
		_verb = verb
		label.text = "%s   %s" % [key_label(&"interact"), verb]
	_shown = true


func hide_prompt() -> void:
	_shown = false


func is_shown() -> bool:
	return _shown


func _process(delta: float) -> void:
	_alpha = move_toward(_alpha, 0.85 if _shown else 0.0, FADE_SPEED * delta)
	label.modulate.a = _alpha


## Nom de la touche (disposition du clavier de l'utilisateur) de la première touche de l'action.
static func key_label(action: StringName) -> String:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k: InputEventKey = ev
			var code: Key = k.keycode
			if k.physical_keycode != KEY_NONE:
				code = k.physical_keycode
				# Touche de la disposition de l'utilisateur (pas disponible sans affichage).
				if DisplayServer.get_name() != "headless":
					code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
			var s: String = OS.get_keycode_string(code)
			return s.to_upper() if not s.is_empty() else "?"
	return "?"
