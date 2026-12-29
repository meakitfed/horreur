class_name ToyBall
extends RigidBody3D
## Une balle lancée : vrai corps qui rebondit et roule, sans dégâts. Chaque machine la simule à partir du
## même lancer ; l'hôte corrige (ToyBox). Se ramasse avec E, ou se prend dans la gueule du compagnon.
## held() / take(compagnon) / release(point) : pour le comportement « rapporte » (hôte).

const GROUP := &"companion_toy"
const REST_SPEED := 0.06
const REST_TIME := 0.4
## Rayon de la zone visée (m) : une balle est petite.
const AIM_RADIUS := 0.16
const SOFT_FIX := 0.05
const HARD_FIX := 1.0

var id: int = 0
var item: StringName = &""
var box: ToyBox
## Pair du dernier lanceur (0 : personne).
var thrower: int = 0
## Compagnon qui la tient (null : personne).
var holder: Companion
## Hôte : compagnon qui vient de la rapporter ; la ramasser, c'est jouer avec lui.
var brought_by: Companion
## Posée, immobile.
var resting: bool = false

var _touch: Area3D
var _mouth: BoneAttachment3D
var _slow_time: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	name = "Toy_%d" % id
	var toy: ToyComponent = ToyComponent.of(ItemStack.new(item))
	collision_layer = 0
	collision_mask = 1
	continuous_cd = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	mass = toy.mass
	linear_damp = toy.linear_damp
	angular_damp = toy.angular_damp
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = toy.bounce
	physics_material_override.friction = toy.friction
	add_child(_sphere(toy.radius))
	add_child(SurvivalRegistry.item(item).make_visual())
	_touch = Area3D.new()
	_touch.name = &"Touch"
	_touch.collision_layer = Interactable.LAYER
	_touch.collision_mask = 0
	_touch.monitoring = false
	_touch.add_child(_sphere(AIM_RADIUS))
	add_child(_touch)
	var it := Interactable.new()
	it.prompt = Pickup.PROMPT % SurvivalRegistry.item(item).name
	it.gesture = &"pickup"
	it.interacted.connect(_on_interacted)
	_touch.add_child(it)


func held() -> bool:
	return is_instance_valid(holder)


## Hôte : le compagnon la prend dans sa gueule.
func take(companion: Companion) -> void:
	box.hold(self, companion)


## Hôte : posée à point.
func release(point: Vector3) -> void:
	box.drop(self, point)


## Vole ou roule depuis at à la vitesse velocity.
func launch(at: Vector3, velocity: Vector3) -> void:
	_let_go()
	global_position = at
	resting = false
	freeze = false
	linear_velocity = velocity
	_slow_time = 0.0


## Correction de l'hôte : petite, elle passe par la vitesse ; grande, la balle est replacée.
func correct(at: Vector3, velocity: Vector3) -> void:
	if held() or resting:
		launch(at, velocity)
		return
	var gap: float = global_position.distance_to(at)
	if gap > HARD_FIX:
		global_position = at
	elif gap > SOFT_FIX:
		global_position = global_position.lerp(at, 0.5)
	linear_velocity = velocity


func rest(at: Vector3) -> void:
	_let_go()
	resting = true
	freeze = true
	global_position = at


func follow(companion: Companion) -> void:
	holder = companion
	resting = false
	freeze = true
	_touch.collision_layer = 0  # Dans la gueule, on vise le chien.
	var t: CompanionCareTuning = companion.def.interactions
	_mouth = BoneAttachment3D.new()
	_mouth.bone_name = t.mouth_bone
	companion.body.skeleton.add_child(_mouth)


func _let_go() -> void:
	holder = null
	_touch.collision_layer = Interactable.LAYER
	if is_instance_valid(_mouth):
		_mouth.queue_free()
	_mouth = null


func _exit_tree() -> void:
	if is_instance_valid(_mouth):
		_mouth.queue_free()


func _process(_delta: float) -> void:
	if held() and is_instance_valid(_mouth):
		global_position = _mouth.global_transform * holder.def.interactions.mouth_offset


## Vrai quand elle ne bouge plus depuis un moment.
func settled(delta: float) -> bool:
	_slow_time = _slow_time + delta if sleeping or linear_velocity.length() < REST_SPEED else 0.0
	return _slow_time >= REST_TIME


func net_route_interact(_it: Interactable) -> Array:
	return [box, &"net_pick", [id]]


func _on_interacted(by: Node3D) -> void:
	if by == null or not by.has_method(&"is_local_player") or bool(by.call(&"is_local_player")):
		box.net_pick(id)


func _sphere(radius: float) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	shape.shape = s
	return shape
