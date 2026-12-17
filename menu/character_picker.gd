class_name CharacterPicker
extends VBoxContainer
## Choix du personnage (menu d'accueil et lobby) : aperçu 3D du personnage sélectionné (qui
## respire et tourne lentement) et un bouton par personnage. Le choix passe par l'autoload
## CharacterSync (diffusé aux autres joueurs) ou, sans lui, directement par CharacterChoice.

const PREVIEW_SIZE := Vector2i(200, 220)
## Angle (radians) jusqu'où le personnage de l'aperçu suit la caméra des yeux et de la tête.
const LOOK_ANGLE := 1.2

var _buttons: Array[Button] = []
var _viewport: SubViewport
var _turntable: Node3D
var _model: CharacterModel
var _look: CharacterLook
var _shown: int = -1


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override(&"separation", 8)
	add_child(MenuStyle.label("Personnage", MenuStyle.TEXT, 18))
	add_child(_make_preview())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 6)
	add_child(row)
	for i: int in CharacterRoster.count():
		var def: Dictionary = CharacterRoster.get_def(i)
		var b := Button.new()
		b.text = "%s\n%s" % [def["name"], def["desc"]]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(102.0, 52.0)
		b.add_theme_font_size_override(&"font_size", 14)
		b.pressed.connect(choose.bind(i))
		row.add_child(b)
		_buttons.append(b)
	_refresh()


## Sélectionne le personnage index (et le transmet aux autres joueurs).
func choose(index: int) -> void:
	var sync: Node = get_node_or_null(^"/root/CharacterSync")
	if sync != null:
		sync.call(&"choose", index)
	else:
		CharacterChoice.set_mine(index)
	_refresh()


func selected() -> int:
	return CharacterChoice.mine


func _process(delta: float) -> void:
	if _turntable != null:
		_turntable.rotation.y += delta * 0.4
		_follow_camera(delta)
	if _shown != CharacterChoice.mine:
		_refresh()


func _refresh() -> void:
	for i: int in _buttons.size():
		_buttons[i].set_pressed_no_signal(i == CharacterChoice.mine)
	if _shown == CharacterChoice.mine or _turntable == null:
		return
	_shown = CharacterChoice.mine
	if _model != null:
		_model.queue_free()
	_model = CharacterModel.create(_shown)
	_turntable.add_child(_model)
	_model.anim_player.play(CharacterModel.anim(&"idle"))
	_look = CharacterLook.attach(_model, null, true, _shown)


## Le personnage suit la caméra du regard tant qu'elle est devant lui, puis regarde devant.
func _follow_camera(delta: float) -> void:
	if _look == null:
		return
	# Le modèle regarde vers -Z : la caméra (+Z) est en face quand le plateau a fait un demi-tour.
	var yaw: float = wrapf(PI - _turntable.rotation.y, -PI, PI)
	_look.aim(delta, yaw if absf(yaw) < LOOK_ANGLE else 0.0, 0.0)


func _make_preview() -> Control:
	var holder := CenterContainer.new()
	var box := SubViewportContainer.new()
	box.custom_minimum_size = Vector2(PREVIEW_SIZE)
	box.stretch = true
	holder.add_child(box)
	_viewport = SubViewport.new()
	_viewport.size = PREVIEW_SIZE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	box.add_child(_viewport)
	var cam := Camera3D.new()
	cam.fov = 32.0
	cam.position = Vector3(0.0, 1.0, 4.0)
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.92, 0.0))
	_viewport.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(30.0), 0.0)
	key.light_energy = 1.1
	_viewport.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.5, 1.6, 1.5)
	fill.light_energy = 0.5
	fill.omni_range = 6.0
	_viewport.add_child(fill)
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_viewport.add_child(_turntable)
	return holder
