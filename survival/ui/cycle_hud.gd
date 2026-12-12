class_name CycleHud
extends CanvasLayer
## Jour, heure et abri du joueur local (en haut à gauche, petit) :
##   « Jour 2/7 · Nuit · 8:41 » puis « Maison peu sûre (2/3) » / « À l'abri · porte barricadée »
##   (rouge dehors quand le soleil est levé ou à l'aube) ;
## et, en haut au centre, l'alerte de chaque phase (tuning.phase_alert_seconds) ; pendant l'aube,
## un compte à rebours « À l'abri ! 0:24 » qui pulse jusqu'au lever du soleil.

const MSG: Dictionary[int, String] = {
	DayCycle.Phase.NUIT: "Nuit %d : sortez chercher des vivres, toujours plus loin",
	DayCycle.Phase.AUBE: "L'aube approche : à l'abri, vite ! (%d s)",
	DayCycle.Phase.JOUR: "Le soleil est levé : dehors, il tue",
	DayCycle.Phase.CREPUSCULE: "Le soleil se couche dans %d s",
}
const DAWN_COUNTDOWN := "À l'abri !  %s"
const OUTSIDE := "Dehors"
const OUTSIDE_SUN := "Dehors : le soleil tue"
const SAFE_OPEN := "Maison sûre (%s) · barricadez la porte"
const SAFE_SHUT := "À l'abri · porte barricadée"
const UNSAFE := "Maison peu sûre (%s)"
const MARGIN := Vector2(22.0, 16.0)

var cycle: DayCycle
var game: SurvivalGame
var clock: Label
var shelter_label: Label
var alert: Label
var countdown: Label
var _alert_left: float = 0.0
var _shelter_left: float = 0.0
var _pulse: float = 0.0


func _init(p_cycle: DayCycle = null, p_game: SurvivalGame = null) -> void:
	name = &"CycleHud"
	layer = HudStyle.LAYER
	cycle = p_cycle
	game = p_game


func _ready() -> void:
	var corner := VBoxContainer.new()
	corner.position = MARGIN
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_theme_constant_override(&"separation", 0)
	add_child(corner)
	clock = HudStyle.label(15, HudStyle.TEXT)
	corner.add_child(clock)
	shelter_label = HudStyle.label(13, HudStyle.DIM)
	corner.add_child(shelter_label)
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 14)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	alert = HudStyle.label(21, HudStyle.CALM, HORIZONTAL_ALIGNMENT_CENTER)
	top.add_child(alert)
	countdown = HudStyle.label(26, HudStyle.DANGER, HORIZONTAL_ALIGNMENT_CENTER)
	top.add_child(countdown)
	if cycle != null:
		cycle.phase_changed.connect(_on_phase)


func _tuning() -> SurvivalTuning:
	return cycle.tuning if cycle != null and cycle.tuning != null else SurvivalRegistry.tuning()


## Texte d'alerte d'une phase.
static func message_for(phase: DayCycle.Phase, day: int, left: float) -> String:
	var m: String = MSG.get(phase, "")
	match phase:
		DayCycle.Phase.NUIT:
			return m % day
		DayCycle.Phase.AUBE, DayCycle.Phase.CREPUSCULE:
			return m % ceili(left)
	return m


## Statut d'abri affiché : [texte, couleur] selon la maison, son rapport, la barricade et le soleil.
static func shelter_text(report: ShelterReport, barricaded: bool, sun_danger: bool) -> Array:
	if report == null:
		return [OUTSIDE_SUN, HudStyle.DANGER] if sun_danger else [OUTSIDE, HudStyle.DIM]
	if not report.ok():
		return [UNSAFE % report.score_text(), HudStyle.DANGER if sun_danger else HudStyle.WARM]
	if not barricaded:
		return [SAFE_OPEN % report.score_text(), HudStyle.WARM]
	return [SAFE_SHUT, HudStyle.SAFE]


func _on_phase(phase: DayCycle.Phase, day: int) -> void:
	if not cycle.running:
		return
	alert.text = message_for(phase, day, cycle.phase_left())
	var danger: bool = phase == DayCycle.Phase.AUBE or phase == DayCycle.Phase.JOUR
	alert.add_theme_color_override(&"font_color", HudStyle.DANGER if danger else HudStyle.CALM)
	_alert_left = _tuning().phase_alert_seconds


func _process(dt: float) -> void:
	if cycle == null or clock == null:
		return
	clock.text = cycle.clock_text()
	if _alert_left > 0.0:
		_alert_left -= dt
		alert.modulate.a = clampf(_alert_left, 0.0, 1.0)
		if _alert_left <= 0.0:
			alert.text = ""
	_update_countdown(dt)
	_shelter_left -= dt
	if _shelter_left <= 0.0:
		_shelter_left = _tuning().local_house_check_seconds
		_update_shelter()


func _update_countdown(dt: float) -> void:
	var dawn: bool = cycle.running and not cycle.over and cycle.phase == DayCycle.Phase.AUBE
	var sheltered: bool = _local_level() == ShelterQuery.Level.ABRI
	if not dawn or sheltered or _alert_left > _tuning().phase_alert_seconds * 0.5:
		countdown.text = ""
		return
	_pulse += dt
	countdown.text = DAWN_COUNTDOWN % HudStyle.duration(cycle.phase_left())
	countdown.modulate.a = 0.65 + 0.35 * sin(_pulse * TAU)


func _local_player() -> Node3D:
	return game.body_fx.player if game != null and game.body_fx != null else null


func _local_level() -> ShelterQuery.Level:
	var p: Node3D = _local_player()
	if p == null or game.shelter == null:
		return ShelterQuery.Level.DEHORS
	return game.shelter.is_protected(p)


func _update_shelter() -> void:
	var p: Node3D = _local_player()
	if p == null or game.shelter == null or not cycle.running or (game.run != null and game.run.local_dead()):
		shelter_label.text = ""
		return
	var h: ProceduralHouse = game.shelter.house_at(p.global_position)
	var report: ShelterReport = game.shelter.report_of(h) if h != null else null
	var barricaded: bool = h != null and game.shelter.is_barricaded(h.house_seed)
	var danger: bool = cycle.is_sun_up() or cycle.phase == DayCycle.Phase.AUBE
	var st: Array = shelter_text(report, barricaded, danger)
	shelter_label.text = String(st[0])
	shelter_label.add_theme_color_override(&"font_color", st[1] as Color)
