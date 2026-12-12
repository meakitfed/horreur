class_name InteractionPrompt
extends CanvasLayer
## Indication d'interaction : petit réticule au centre de l'écran (point discret ; anneau plus
## clair quand on vise un objet interactif) et, juste dessous, « [E]  Ouvrir la porte » : vraie
## touche de l'action « interact » (remappage et disposition du clavier compris) et texte de l'objet
## visé (selon son état réel), en fondu.

const FADE_SPEED := 8.0
const TEXT_COLOR := Color(0.84, 0.82, 0.76)
const KEY_COLOR := Color(0.95, 0.93, 0.86)

var label: RichTextLabel
var reticle: Reticle
var _alpha: float = 0.0
var _shown: bool = false
var _verb: String = ""
var _key: String = ""


func _ready() -> void:
	layer = 5
	reticle = Reticle.new()
	reticle.name = "Reticle"
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.custom_minimum_size = Vector2(24, 24)
	reticle.offset_left = -12.0
	reticle.offset_top = -12.0
	reticle.offset_right = 12.0
	reticle.offset_bottom = 12.0
	add_child(reticle)
	label = RichTextLabel.new()
	label.name = "Prompt"
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.offset_left = -220.0
	label.offset_right = 220.0
	label.offset_top = 26.0
	label.offset_bottom = 56.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"normal_font_size", 16)
	label.add_theme_font_size_override(&"bold_font_size", 16)
	label.add_theme_color_override(&"default_color", TEXT_COLOR)
	label.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override(&"shadow_offset_x", 1)
	label.add_theme_constant_override(&"shadow_offset_y", 1)
	label.modulate.a = 0.0
	add_child(label)


## Affiche l'invite pour le texte verb (« Ouvrir la porte »...) ; touche relue (remappage).
func show_for(verb: String) -> void:
	var key: String = key_label(&"interact")
	if verb != _verb or key != _key:
		_verb = verb
		_key = key
		label.text = "[color=#%s][b][%s][/b][/color]  %s" % [KEY_COLOR.to_html(false), key, verb]
	_shown = true


func hide_prompt() -> void:
	_shown = false


func is_shown() -> bool:
	return _shown


## Texte affiché (sans balises).
func text() -> String:
	return label.get_parsed_text()


func _process(delta: float) -> void:
	_alpha = move_toward(_alpha, 0.9 if _shown else 0.0, FADE_SPEED * delta)
	label.modulate.a = _alpha
	reticle.focus = _alpha / 0.9


## Nom de la touche (disposition du clavier de l'utilisateur) de la première touche de l'action ;
## à défaut, le bouton de souris ou de manette.
static func key_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k: InputEventKey = ev
			var code: Key = k.keycode
			if k.physical_keycode != KEY_NONE:
				code = k.physical_keycode
				# Touche de la disposition de l'utilisateur (pas disponible sans affichage).
				if DisplayServer.get_name() != "headless":
					var mapped: Key = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
					if mapped != KEY_NONE:
						code = mapped
			var s: String = OS.get_keycode_string(code)
			return s.to_upper() if not s.is_empty() else "?"
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventMouseButton:
			return "Souris %d" % (ev as InputEventMouseButton).button_index
		if ev is InputEventJoypadButton:
			return "Manette %d" % (ev as InputEventJoypadButton).button_index
	return "?"


## Réticule : point discret au repos ; anneau et point plus clairs quand on vise un objet
## interactif (focus 0..1, en fondu).
class Reticle extends Control:
	var focus: float = 0.0:
		set(v):
			if not is_equal_approx(v, focus):
				focus = v
				queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var col := Color(0.9, 0.88, 0.82, lerpf(0.35, 0.9, focus))
		draw_circle(c, lerpf(1.6, 2.0, focus), col, true, -1.0, true)
		if focus > 0.01:
			draw_arc(c, lerpf(4.0, 7.0, focus), 0.0, TAU, 32, Color(col, 0.75 * focus), 1.5, true)
