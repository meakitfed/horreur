class_name SandboxCage
extends Node3D
## Cage vitrée d'un monstre et ses leviers. Repère : milieu de la vitre au sol, la cage s'étend vers -Z.
## Dérivée : spawn(), remove(), has_monster(), _apply_sleep(), title(), id().

const GLASS := Color(0.6, 0.78, 0.85, 0.16)
const RAIL := Color(0.85, 0.65, 0.1)
## Couche des barrières : seul le joueur du bac à sable la heurte (Sandbox lui ajoute ce masque).
const RAIL_LAYER := 1 << 9
const RAIL_HEIGHT := 1.0

var sandbox: Sandbox
var is_open: bool = false
var asleep: bool = false

var _door: AnimatableBody3D
var _rail: StaticBody3D
var _door_x: float = 0.0


# --------------------------------------------------------------------------- à surcharger

func id() -> StringName:
	return &""


func title() -> String:
	return ""


func spawn() -> void:
	pass


func remove() -> void:
	pass


func has_monster() -> bool:
	return false


func _apply_sleep() -> void:
	pass


# --------------------------------------------------------------------------- construction

## Vitre fixe et linteau ; la porte vient après le navmesh, qui passe donc dans l'embrasure.
func build() -> void:
	var t: SandboxTuning = sandbox.tuning
	var w: float = t.cage_size.x
	_door_x = (w - t.cage_door.x) * 0.5
	sandbox.kit.block(self, Vector3(w - t.cage_door.x, t.wall_height, 0.08), Vector3(-t.cage_door.x * 0.5, t.wall_height * 0.5, 0.0), GLASS)
	var lintel: float = t.wall_height - t.cage_door.y
	sandbox.kit.block(self, Vector3(t.cage_door.x, lintel, 0.08), Vector3(_door_x, t.wall_height - lintel * 0.5, 0.0), t.wall_color)
	# Pupitre : devant le mur de gauche, à la barrière.
	sandbox.kit.block(self, Vector3(t.cage_wall, 2.75, 0.1), _desk_at() + Vector3.UP * 1.375, t.wall_color)


func populate() -> void:
	var t: SandboxTuning = sandbox.tuning
	_door = AnimatableBody3D.new()
	_door.sync_to_physics = false
	sandbox.kit.fill(_door, Vector3(t.cage_door.x + 0.1, t.cage_door.y, 0.06), Color(GLASS, 0.3))
	_door.position = Vector3(_door_x, t.cage_door.y * 0.5, 0.1)
	add_child(_door)
	_rail = add_rail(self, sandbox.kit, Vector3(t.cage_size.x, 0.0, 0.08), Vector3(0.0, 0.0, t.rail_distance))
	sandbox.kit.light(self, Vector3(0.0, t.wall_height - 0.35, -t.cage_size.y * 0.5))
	sandbox.kit.label(self, title(), Vector3(-t.cage_door.x * 0.5, 2.95, 0.06), 0.26)
	var p: SandboxPanel = SandboxPanel.create(sandbox, title(), 4)
	p.position = _desk_at() + Vector3(0.0, 0.0, 0.09)
	add_child(p)
	p.button(StringName("monstre/%s/apparaitre" % id()), "Faire apparaître", func(_by: Node3D) -> void: spawn())
	p.button(StringName("monstre/%s/retirer" % id()), "Retirer", func(_by: Node3D) -> void: remove())
	p.lever(StringName("monstre/%s/porte" % id()), "Porte ouverte", false, func(on: bool, _by: Node3D) -> void: set_open(on))
	p.lever(StringName("monstre/%s/dormir" % id()), "Endormi", false, func(on: bool, _by: Node3D) -> void: set_asleep(on))


## Barrière basse à l'œil, haute pour le joueur : on ne saute pas par-dessus.
static func add_rail(parent: Node, kit: SandboxKit, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = RAIL_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 3.2, size.z)
	shape.shape = box
	shape.position.y = 1.6
	body.add_child(shape)
	for y: float in [RAIL_HEIGHT * 0.5, RAIL_HEIGHT]:
		body.add_child(kit.slab(Vector3(size.x, 0.06, 0.06), Vector3(0.0, y, size.z * 0.5), RAIL))
	body.position = at
	parent.add_child(body)
	return body


func _desk_at() -> Vector3:
	var t: SandboxTuning = sandbox.tuning
	return Vector3(-(t.cage_size.x + t.cage_wall) * 0.5, 0.0, t.rail_distance)


# --------------------------------------------------------------------------- état

func set_open(on: bool) -> void:
	is_open = on
	_rail.collision_layer = 0 if on else RAIL_LAYER
	_rail.visible = not on


func set_asleep(on: bool) -> void:
	asleep = on
	_apply_sleep()


## La porte coulisse devant la vitre.
func _physics_process(delta: float) -> void:
	if _door != null:
		var goal: float = _door_x - sandbox.tuning.cage_door.x if is_open else _door_x
		_door.position.x = move_toward(_door.position.x, goal, sandbox.tuning.door_speed * delta)


## Milieu de la cage (monde).
func center() -> Vector3:
	return to_global(Vector3(0.0, 0.05, -sandbox.tuning.cage_size.y * 0.5))


## Intérieur de la cage à plat (monde).
func area() -> Rect2:
	var s: Vector2 = sandbox.tuning.cage_size
	var a: Vector3 = to_global(Vector3(-s.x * 0.5, 0.0, 0.0))
	var b: Vector3 = to_global(Vector3(s.x * 0.5, 0.0, -s.y))
	return Rect2(Vector2(a.x, a.z), Vector2(b.x - a.x, b.z - a.z)).abs()
