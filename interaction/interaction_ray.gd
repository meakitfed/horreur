class_name InteractionRay
extends Node3D
## Rayon d'interaction du joueur : à placer comme enfant de sa caméra (il vise vers -Z de son
## parent). À chaque image de physique, il cherche l'Interactable visé à moins de reach mètres
## (les murs et meubles de la couche 1 arrêtent le rayon, pas les Area3D sans interaction),
## tient à jour l'invite et le réticule à l'écran, et
## sur l'action « interact » fait jouer le geste du joueur (Interactable.gesture) puis appelle
## Interactable.request(cible, joueur) (interact(), ou le réseau).
## Le joueur est le premier ancêtre CharacterBody3D (ou le parent du parent à défaut).

## L'objet visé a changé (null : plus rien).
signal target_changed(target: Interactable)

@export var reach: float = 2.5
## Couches touchées : le décor qui arrête le rayon (1) et les corps d'interaction.
@export_flags_3d_physics var mask: int = 1 | Interactable.LAYER
## Crée l'invite à l'écran.
@export var show_prompt: bool = true

var target: Interactable
## Point touché par le dernier rayon (la main s'y tend).
var hit_point := Vector3.INF
var prompt: InteractionPrompt
var _user: Node3D
var _exclude: Array[RID] = []


func _ready() -> void:
	var n: Node = get_parent()
	while n != null and not n is CharacterBody3D:
		n = n.get_parent()
	_user = n as Node3D if n != null else get_parent().get_parent() as Node3D
	if _user is CollisionObject3D:
		_exclude.append((_user as CollisionObject3D).get_rid())
	if show_prompt:
		prompt = InteractionPrompt.new()
		prompt.name = "InteractionPrompt"
		add_child(prompt)


func _physics_process(_delta: float) -> void:
	_set_target(probe())
	if prompt != null:
		prompt.visible = _user.get(&"input_enabled") != false
	if target != null and Input.is_action_just_pressed(&"interact") and _user.get(&"input_enabled") != false:
		use(target)


## Interagit avec it : le personnage tend la main vers le point visé (méthode du joueur
## begin_gesture(geste[, point]) -> délai en s), puis la demande part quand la main arrive (aussitôt
## sans geste).
func use(it: Interactable) -> void:
	var delay: float = 0.0
	if not it.gesture.is_empty() and _user.has_method(&"begin_gesture"):
		var args: Array = [it.gesture, hit_point]
		delay = _user.callv(&"begin_gesture", args.slice(0, _user.get_method_argument_count(&"begin_gesture")))
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		if not is_instance_valid(it) or not is_instance_valid(_user) or not it.enabled:
			return
	Interactable.request(it, _user)


## Interactable visé en ce moment (lancer le rayon sans rien changer).
func probe() -> Interactable:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = global_position
	var dir: Vector3 = -global_transform.basis.z.normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, mask, _exclude)
	q.collide_with_areas = true
	var hit: Dictionary = space.intersect_ray(q)
	# Les zones sans interaction (zone intérieure, capteurs...) n'arrêtent pas le regard.
	for i: int in 6:
		if hit.is_empty() or not hit["collider"] is Area3D or Interactable.of(hit["collider"]) != null:
			break
		var ex: Array[RID] = q.exclude
		ex.append(hit["rid"])
		q.exclude = ex
		hit = space.intersect_ray(q)
	if hit.is_empty():
		return null
	hit_point = hit["position"]
	var it: Interactable = Interactable.of(hit["collider"])
	if it != null and it.max_distance > 0.0 and from.distance_to(hit["position"]) > it.max_distance:
		return null
	return it


func _set_target(it: Interactable) -> void:
	if it == target:
		if prompt != null and it != null:
			prompt.show_for(it.prompt)
		return
	if target != null and is_instance_valid(target):
		target.focus_changed.emit(false)
	target = it
	if target != null:
		target.focus_changed.emit(true)
	if prompt != null:
		if target != null:
			prompt.show_for(target.prompt)
		else:
			prompt.hide_prompt()
	target_changed.emit(target)
