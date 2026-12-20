class_name CellarTour
extends CanvasLayer
## Debug (builds de debug seulement) : F6 téléporte le joueur local devant la cave suivante du
## monde (ctx.cellars, caves reliées à la mine d'abord), en boucle, avec un message à l'écran.

const KEY := KEY_F6
const MESSAGE_TIME := 3.0

## Fournit [GenContext, joueur local] ; null ou monde en cours de génération : rien.
var source: Callable

var _index: int = -1
var _seed: int = -1
var _label: Label
var _timer: float = 0.0


func _ready() -> void:
	layer = 5
	_label = Label.new()
	_label.position = Vector2(24.0, 64.0)
	_label.add_theme_font_size_override(&"font_size", 22)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 6)
	_label.visible = false
	add_child(_label)


func _process(delta: float) -> void:
	if _timer > 0.0:
		_timer -= delta
		_label.visible = _timer > 0.0


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY:
		var got: Array = source.call() if source.is_valid() else []
		if got.size() == 2 and got[0] != null and got[1] != null:
			_show(next(got[0] as GenContext, got[1] as Node3D))
			get_viewport().set_input_as_handled()


## Caves dans l'ordre de visite : reliées à la mine d'abord, puis les autres.
static func ordered(ctx: GenContext) -> Array[CellarSpot]:
	var out: Array[CellarSpot] = []
	for mine: bool in [true, false]:
		for s: CellarSpot in ctx.cellars:
			if s.mine == mine:
				out.append(s)
	return out


## Téléporte le joueur à la cave suivante ; renvoie le message affiché.
func next(ctx: GenContext, player: Node3D) -> String:
	var spots: Array[CellarSpot] = ordered(ctx)
	if spots.is_empty():
		return "Aucune cave dans ce monde"
	if ctx.world_seed != _seed:
		_seed = ctx.world_seed
		_index = -1
	_index = (_index + 1) % spots.size()
	var s: CellarSpot = spots[_index]
	player.global_position = s.position
	player.rotation = Vector3(0.0, s.yaw, 0.0)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	return "Cave %d/%d (%s)" % [_index + 1, spots.size(), "reliée à la mine" if s.mine else "sans trappe"]


func _show(text: String) -> void:
	print("CellarTour : " + text)
	_label.text = text + "   [F6 : suivante]"
	_label.visible = true
	_timer = MESSAGE_TIME
