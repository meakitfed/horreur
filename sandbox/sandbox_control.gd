class_name SandboxControl
extends StaticBody3D
## Bouton (action à chaque appui) ou levier (deux positions, voyant vert ou rouge) d'un SandboxPanel. Se vise et
## s'actionne avec E comme tout Interactable.

const SIZE := Vector3(0.94, 0.36, 0.05)
const IDLE := Color(0.16, 0.2, 0.27)
const ON := Color(0.12, 0.4, 0.18)
const OFF := Color(0.42, 0.13, 0.12)

var is_lever: bool = false
var on: bool = false
## Bouton : func(par: Node3D). Levier : func(position: bool, par: Node3D).
var action: Callable

var _kit: SandboxKit
var _text: String = ""
var _plate: MeshInstance3D
var _label: Label3D
var _touch: Interactable


static func create(kit: SandboxKit, text: String, p_action: Callable, lever: bool = false, initial: bool = false) -> SandboxControl:
	var c := SandboxControl.new()
	c._kit = kit
	c._text = text
	c.action = p_action
	c.is_lever = lever
	c.on = initial
	return c


func _ready() -> void:
	collision_layer = Interactable.LAYER
	collision_mask = 0
	_kit.fill(self, SIZE, IDLE)
	_plate = get_child(0) as MeshInstance3D
	_label = _kit.label(self, "", Vector3(0.0, 0.0, SIZE.z * 0.5 + 0.004), 0.075, SIZE.x - 0.06)
	_touch = Interactable.new()
	_touch.gesture = &"switch"
	_touch.interacted.connect(press)
	add_child(_touch)
	_refresh()


func press(by: Node3D) -> void:
	if is_lever:
		set_on(not on)
		action.call(on, by)
	else:
		action.call(by)


## Position affichée d'un levier, sans rejouer son action.
func set_on(value: bool) -> void:
	on = value
	_refresh()


func set_text(text: String) -> void:
	_text = text
	_refresh()


func _refresh() -> void:
	if _label == null:
		return
	_label.text = "%s : %s" % [_text, "oui" if on else "non"] if is_lever else _text
	_touch.prompt = _text
	_plate.material_override = _kit.material((ON if on else OFF) if is_lever else IDLE)
