class_name CareTouch
extends Area3D
## Zone d'un compagnon que le joueur vise (ne bloque personne) : invite et geste selon la situation, E
## maintenu pour continuer à le caresser. Reçoit aussi les coups d'armes (MonsterTargets.OTHERS).

const GESTURES: Dictionary[StringName, StringName] = {
	CareRules.FEED: &"offer",
	CareRules.PLACE: &"offer",
	CareRules.HEAL: &"offer",
	CareRules.BALL: &"pickup",
}
const DEFAULT_GESTURE := &"pet"

var care: CompanionCare
var interactable: Interactable
## Action proposée par l'invite en ce moment.
var action: StringName = CareRules.PET
var _grip: GripPoint
var _held_time: float = 0.0


func _init() -> void:
	name = &"Touch"


func _ready() -> void:
	collision_layer = Interactable.LAYER
	collision_mask = 0
	monitoring = false
	add_to_group(MonsterTargets.OTHERS)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = care.tuning.touch_size
	shape.shape = box
	shape.position.y = care.tuning.touch_height
	add_child(shape)
	interactable = Interactable.new()
	interactable.interacted.connect(_on_interacted)
	interactable.focus_changed.connect(_on_focus)
	add_child(interactable)
	_grip = GripPoint.add(self, Transform3D(Basis.IDENTITY, Vector3.UP * care.tuning.touch_height), ActionKey.Style.NEUTRAL, true)
	refresh()
	set_process(false)


## Invite, geste et point de contact du moment, pour le joueur local.
func refresh() -> void:
	var s: CareSituation = care.situation(care.game.items.local_peer())
	var held: ItemStack = care.local_held()
	action = CareRules.choose(s, held)
	interactable.prompt = CareRules.prompt(action, s, held)
	interactable.gesture = GESTURES.get(action, DEFAULT_GESTURE)
	_grip.global_position = _contact_point()


## Où la main se pose : le ventre ; la tête pour lui tendre ou lui prendre quelque chose ; sinon, de la tête à la
## croupe, ce qui est le plus près du joueur.
func _contact_point() -> Vector3:
	if action == CareRules.BELLY:
		return hit_center()
	var body: CompanionBody = care.companion.body
	var up: Vector3 = Vector3.UP * care.tuning.pet_height
	var head: Vector3 = body.head_position() + up
	var player: Node3D = care.game.body_fx.player
	if GESTURES.has(action) or player == null:
		return head
	var hips: int = body.skeleton.find_bone(body.tuning.root_bone)
	var rump: Vector3 = body.skeleton.global_transform * body.skeleton.get_bone_global_pose(hips).origin + up
	return Geometry3D.get_closest_point_to_segment(player.global_position + Vector3.UP, head, rump)


## Visé : l'invite suit l'objet en main et son état ; E maintenu : la caresse continue.
func _process(delta: float) -> void:
	refresh()
	var player: Node3D = care.game.body_fx.player
	if not CareRules.repeats(action) or player == null or player.get(&"input_enabled") == false or not Input.is_action_pressed(&"interact"):
		_held_time = 0.0
		return
	_held_time += delta
	if _held_time >= care.tuning.hold_interval:
		_held_time = 0.0
		player.call(&"begin_gesture", interactable.gesture, _grip.global_position)
		care.net_care(action)


func _on_focus(focused: bool) -> void:
	_held_time = 0.0
	set_process(focused)
	if focused:
		refresh()


## Adresse réseau (NetInteract) : la demande, pas l'interaction elle-même.
func net_route_interact(_it: Interactable) -> Array:
	return [care, &"net_care", [action]]


## Sans aiguillage réseau (tests, outils) : demande directe.
func _on_interacted(by: Node3D) -> void:
	if by == null or not by.has_method(&"is_local_player") or bool(by.call(&"is_local_player")):
		care.net_care(action)


# --------------------------------------------------------------------------- cible des armes

func apply_hit(hit: MonsterHit) -> bool:
	return care.struck(hit)


func hit_center() -> Vector3:
	return global_position + Vector3.UP * care.tuning.hit_height


func hit_radius() -> float:
	return care.tuning.hit_radius
