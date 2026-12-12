class_name Notifications
extends CanvasLayer
## Notifications courtes du joueur local (« Inventaire plein », « Maison sûre (3/3) », « Cuire… ») :
## une pile de lignes au-dessus de la barre rapide, en fondu (tuning.notify_seconds,
## notify_fade_seconds), au plus tuning.notify_max ; un message identique au dernier le relance
## au lieu de s'empiler. Source : SurvivalItems.message (messages de l'hôte compris) ; push(texte).

## Hauteur du bas de la pile au-dessus du bord de l'écran (au-dessus de la barre rapide).
const BOTTOM_OFFSET := 112.0
const FONT_SIZE := 17

var tuning: SurvivalTuning
var column: VBoxContainer
## Lignes affichées et temps restant de chacune.
var lines: Array[Label] = []
var _left: Array[float] = []


func _init(t: SurvivalTuning = null) -> void:
	name = &"Notifications"
	layer = HudStyle.LAYER
	tuning = t if t != null else SurvivalRegistry.tuning()


func _ready() -> void:
	column = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	column.offset_bottom = -BOTTOM_OFFSET
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)


## Affiche un message court (vide : ignoré).
func push(text: String, color: Color = HudStyle.TEXT) -> void:
	if text.strip_edges() == "":
		return
	if column == null:
		_ready()
	if not lines.is_empty() and lines[-1].text == text:
		_left[-1] = tuning.notify_seconds
		lines[-1].modulate.a = 1.0
		return
	var l: Label = HudStyle.label(FONT_SIZE, color, HORIZONTAL_ALIGNMENT_CENTER)
	l.text = text
	column.add_child(l)
	lines.append(l)
	_left.append(tuning.notify_seconds)
	while lines.size() > maxi(tuning.notify_max, 1):
		_drop(0)


## Textes affichés (du plus ancien au plus récent).
func texts() -> PackedStringArray:
	var out := PackedStringArray()
	for l: Label in lines:
		out.append(l.text)
	return out


func _process(dt: float) -> void:
	for i: int in range(lines.size() - 1, -1, -1):
		_left[i] -= dt
		lines[i].modulate.a = clampf(_left[i] / maxf(tuning.notify_fade_seconds, 0.01), 0.0, 1.0)
		if _left[i] <= 0.0:
			_drop(i)


func _drop(i: int) -> void:
	lines[i].queue_free()
	lines.remove_at(i)
	_left.remove_at(i)
