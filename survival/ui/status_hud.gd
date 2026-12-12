class_name StatusHud
extends CanvasLayer
## État du joueur local (en bas à gauche, discret) : quatre jauges fines (santé, faim, fatigue,
## endurance ; l'endurance n'apparaît qu'entamée) et, au-dessus, les effets actifs (« Ivresse ×2
## 45 s », symptômes d'une maladie, immunité). Opacité de repos tuning.hud_idle_alpha ; pleine
## pendant tuning.hud_wake_seconds après une variation de tuning.hud_wake_delta, et tant qu'une
## jauge est basse (tuning.hud_low_fraction, en rouge) ou qu'un effet change. Masqué une fois mort.
## Source : SurvivorStats du joueur local (valeurs reçues de l'hôte chez un client, badges()).

const MARGIN := Vector2(22.0, 22.0)
const ROW := ["health", "satiety", "fatigue", "stamina"]
const NAMES := {"health": "Santé", "satiety": "Faim", "fatigue": "Fatigue", "stamina": "Endurance"}
## Fatigue : la jauge monte (rouge quand elle est haute) ; les autres baissent.
const RISING := ["fatigue"]
const SICK := Color(0.62, 0.74, 0.42)
## Rafraîchissement des textes d'effets (temps restants) (s).
const EFFECTS_REFRESH := 0.25

var game: SurvivalGame
var root: VBoxContainer
var gauges: VitalsGauge
var effects_box: VBoxContainer
var _last: Dictionary = {}
var _wake: float = 0.0
var _effects_left: float = 0.0
var _effects_sig: String = ""


func _init(p_game: SurvivalGame = null) -> void:
	name = &"StatusHud"
	layer = HudStyle.LAYER
	game = p_game


func _ready() -> void:
	root = VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	root.offset_left = MARGIN.x
	root.offset_bottom = -MARGIN.y
	root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.alignment = BoxContainer.ALIGNMENT_END
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override(&"separation", 6)
	add_child(root)
	effects_box = VBoxContainer.new()
	effects_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects_box.add_theme_constant_override(&"separation", 0)
	root.add_child(effects_box)
	gauges = VitalsGauge.new()
	root.add_child(gauges)


func _tuning() -> SurvivalTuning:
	return game.tuning if game != null and game.tuning != null else SurvivalRegistry.tuning()


func _stats() -> SurvivorStats:
	return game.local_stats() if game != null else null


## Fractions 0..1 des jauges du joueur local (vide sans joueur local).
func values() -> Dictionary:
	var s: SurvivorStats = _stats()
	if s == null:
		return {}
	var t: SurvivalTuning = _tuning()
	return {
		"health": s.health / maxf(t.max_health, 0.01),
		"satiety": s.satiety / maxf(t.max_satiety, 0.01),
		"fatigue": s.fatigue / maxf(t.max_fatigue, 0.01),
		"stamina": s.stamina / maxf(s.stamina_cap(), 0.01),
	}


## Vrai si la jauge est dans la zone basse (haute pour la fatigue).
static func is_low(key: String, fraction: float, low: float) -> bool:
	return fraction >= 1.0 - low if RISING.has(key) else fraction <= low


## Textes des effets affichés.
func effect_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for c: Node in effects_box.get_children():
		if c is Label and not c.is_queued_for_deletion():
			out.append((c as Label).text)
	return out


## Texte d'un effet : « Ivresse ×2  45 s ».
static func badge_text(b: Array) -> String:
	var txt: String = String(b[3])
	if int(b[1]) > 1:
		txt += " ×%d" % int(b[1])
	if float(b[2]) >= 0.0:
		txt += "  " + HudStyle.duration(float(b[2]))
	return txt


func _process(dt: float) -> void:
	if root == null:
		return
	var t: SurvivalTuning = _tuning()
	var dead: bool = game != null and game.run != null and game.run.local_dead()
	var v: Dictionary = values()
	root.visible = not dead and not v.is_empty()
	if not root.visible:
		return
	_wake = maxf(_wake - dt, 0.0)
	var any_low: bool = false
	for k: String in ROW:
		var f: float = float(v[k])
		any_low = any_low or is_low(k, f, t.hud_low_fraction)
		var scale: float = t.max_health if k == "health" else 100.0
		if absf(f - float(_last.get(k, f))) * scale >= t.hud_wake_delta:
			_wake = t.hud_wake_seconds
			_last[k] = f
		elif not _last.has(k):
			_last[k] = f
	_effects_left -= dt
	if _effects_left <= 0.0:
		_effects_left = EFFECTS_REFRESH
		_refresh_effects()
	gauges.show_stamina = float(v["stamina"]) < 0.995
	gauges.low = t.hud_low_fraction
	gauges.set_values(v)
	var target: float = 1.0 if _wake > 0.0 or any_low else t.hud_idle_alpha
	gauges.modulate.a = move_toward(gauges.modulate.a, target, dt * 2.0)
	effects_box.modulate.a = move_toward(effects_box.modulate.a, maxf(target, 0.75), dt * 2.0)


func _refresh_effects() -> void:
	var s: SurvivorStats = _stats()
	var list: Array = s.badges() if s != null else []
	var sig: String = str(list.map(func(b: Array) -> String: return "%s:%d" % [b[0], b[1]]))
	if sig != _effects_sig:
		_effects_sig = sig
		_wake = _tuning().hud_wake_seconds
	var labels: Array[Node] = effects_box.get_children()
	for i: int in maxi(labels.size(), list.size()):
		if i >= list.size():
			labels[i].queue_free()
			continue
		var b: Array = list[i]
		var l: Label = labels[i] as Label if i < labels.size() else null
		if l == null:
			l = HudStyle.label(14)
			effects_box.add_child(l)
		l.text = "• " + badge_text(b)
		var tint: Color = b[5] if b[5] is Color else Color.WHITE
		var col: Color = SICK if bool(b[4]) else (tint.lerp(HudStyle.TEXT, 0.35) if not tint.is_equal_approx(Color.WHITE) else HudStyle.WARM)
		l.add_theme_color_override(&"font_color", col)


## Jauges fines dessinées : nom à gauche, trait à droite (rouge en zone basse).
class VitalsGauge extends Control:
	const W := 150.0
	const NAME_W := 74.0
	const ROW_H := 15.0
	const BAR_H := 3.0

	var show_stamina: bool = false
	var low: float = 0.25
	var _v: Dictionary = {}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(NAME_W + W, ROW_H * 4.0)

	func set_values(v: Dictionary) -> void:
		_v = v
		queue_redraw()

	func rows() -> Array[String]:
		var out: Array[String] = []
		for k: String in StatusHud.ROW:
			if k != "stamina" or show_stamina:
				out.append(k)
		return out

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var y: float = size.y - ROW_H * rows().size()
		for k: String in rows():
			var f: float = clampf(float(_v.get(k, 0.0)), 0.0, 1.0)
			var bad: bool = StatusHud.is_low(k, f, low)
			var col: Color = HudStyle.DANGER if bad else HudStyle.TEXT
			var base: float = y + ROW_H * 0.5
			draw_string_outline(font, Vector2(0.0, base + 4.0), String(StatusHud.NAMES[k]), HORIZONTAL_ALIGNMENT_LEFT, NAME_W, 12, 3, Color(0, 0, 0, 0.8))
			draw_string(font, Vector2(0.0, base + 4.0), String(StatusHud.NAMES[k]), HORIZONTAL_ALIGNMENT_LEFT, NAME_W, 12, col)
			draw_rect(Rect2(NAME_W, base - BAR_H * 0.5, W, BAR_H), Color(0.0, 0.0, 0.0, 0.45))
			draw_rect(Rect2(NAME_W, base - BAR_H * 0.5, W * f, BAR_H), col)
			y += ROW_H
