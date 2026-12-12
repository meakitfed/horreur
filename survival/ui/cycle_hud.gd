class_name CycleHud
extends CanvasLayer
## Horloge minimale (en haut : « Jour 2/7 · Nuit · 8:41 ») et alertes de phase du joueur local
## (aube : à l'abri ; jour : ne pas sortir ; crépuscule : bientôt la nuit ; nuit : chercher des vivres).
## L'interface complète viendra en phase 8.

const ALERT_SECONDS := 6.0
const MSG: Dictionary[int, String] = {
	DayCycle.Phase.NUIT: "Nuit %d : sortez chercher des vivres, toujours plus loin",
	DayCycle.Phase.AUBE: "L'aube approche : à l'abri, vite ! (%d s)",
	DayCycle.Phase.JOUR: "Le soleil est levé : dehors, il tue",
	DayCycle.Phase.CREPUSCULE: "Le soleil se couche dans %d s",
}
const COLOR_ALERT := Color(1.0, 0.55, 0.35)
const COLOR_CALM := Color(0.8, 0.85, 0.95)

var cycle: DayCycle
var clock: Label
var alert: Label
var _alert_left: float = 0.0


func _init(p_cycle: DayCycle = null) -> void:
	name = &"CycleHud"
	layer = 5
	cycle = p_cycle


func _ready() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	clock = _label(15)
	box.add_child(clock)
	alert = _label(22)
	box.add_child(alert)
	if cycle != null:
		cycle.phase_changed.connect(_on_phase)


func _label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_outline_color", Color.BLACK)
	l.add_theme_constant_override(&"outline_size", 4)
	return l


## Texte d'alerte d'une phase.
static func message_for(phase: DayCycle.Phase, day: int, left: float) -> String:
	var m: String = MSG.get(phase, "")
	match phase:
		DayCycle.Phase.NUIT:
			return m % day
		DayCycle.Phase.AUBE, DayCycle.Phase.CREPUSCULE:
			return m % ceili(left)
	return m


func _on_phase(phase: DayCycle.Phase, day: int) -> void:
	if not cycle.running:
		return
	alert.text = message_for(phase, day, cycle.phase_left())
	var danger: bool = phase == DayCycle.Phase.AUBE or phase == DayCycle.Phase.JOUR
	alert.add_theme_color_override(&"font_color", COLOR_ALERT if danger else COLOR_CALM)
	_alert_left = ALERT_SECONDS


func _process(dt: float) -> void:
	if cycle == null or clock == null:
		return
	clock.text = cycle.clock_text()
	if _alert_left > 0.0:
		_alert_left -= dt
		if _alert_left <= 0.0:
			alert.text = ""
