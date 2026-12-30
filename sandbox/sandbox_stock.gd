class_name SandboxStock
extends Node
## Objets posés du bac à sable : de vrais objets au sol de SurvivalItems (diffusion « dropped »), reposés à leur
## place un moment après avoir été pris.

class Slot:
	var item: StringName
	var at: Vector3
	var wait: float = 0.0
	var respawns: bool = true

var items: SurvivalItems
var respawn_seconds: float = 2.0
var slots: Dictionary[String, Slot] = {}

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = &"Stock"
	_rng.randomize()


## key : adresse d'objet au sol, « d:<nom> ». once : ne réapparaît pas ; reposé à l'appel suivant.
func put(key: String, item: StringName, at: Vector3, once: bool = false) -> void:
	var s := Slot.new()
	s.item = item
	s.at = at
	s.respawns = not once
	slots[key] = s
	_place(key)


func _physics_process(delta: float) -> void:
	for key: String in slots:
		var s: Slot = slots[key]
		if not s.respawns or items.dropped.has(key):
			s.wait = respawn_seconds
			continue
		s.wait -= delta
		if s.wait <= 0.0:
			_place(key)


func _place(key: String) -> void:
	if items.dropped.has(key):
		return
	var s: Slot = slots[key]
	s.wait = respawn_seconds
	var stack: ItemStack = fresh(s.item)
	items.game.sync.broadcast(&"dropped", [key, stack.to_array(), s.at])


## Exemplaire neuf, avec l'état tiré par ses composants (maladies d'un aliment…).
func fresh(item: StringName) -> ItemStack:
	var stack := ItemStack.new(item)
	for c: ItemComponent in stack.def().components:
		c.init_state(stack, _rng)
	return stack
