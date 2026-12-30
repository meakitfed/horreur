class_name CompanionDoors
extends RefCounted
## Portes sur le chemin d'un compagnon : assez ouverte (ou sortie d'un gond), il passe à travers le battant ;
## fermée ou barricadée, elle est notée dans `door`. Tenu par CompanionMover.

const CHECK := 0.1
## Hauteur (m) des rayons devant lui.
const EYE := 0.45

## Porte fermée qui l'arrête (null : aucune).
var door: Node3D

var _root: CharacterBody3D
var _tuning: CompanionTuning
var _open: Array[PhysicsBody3D] = []
var _in: float = 0.0


func _init(root: CharacterBody3D, tuning: CompanionTuning) -> void:
	_root = root
	_tuning = tuning


## Battants qu'il traverse en ce moment.
func open_rids() -> Array[RID]:
	var out: Array[RID] = []
	for v: Variant in _open:
		if is_instance_valid(v):
			out.append((v as PhysicsBody3D).get_rid())
	return out


## Chaque image physique ; heading : direction du chemin (zéro : aucune).
func watch(delta: float, moving: bool, heading: Vector3, ignored: Array[RID]) -> void:
	_in -= delta
	if _in > 0.0:
		return
	_in = CHECK
	var here: Vector3 = _root.global_position
	for i: int in range(_open.size() - 1, -1, -1):
		var v: Variant = _open[i]
		if not is_instance_valid(v):
			_open.remove_at(i)
			continue
		var d: PhysicsBody3D = v
		if not _passable(d) and d.global_position.distance_to(here) > 1.6:
			_root.remove_collision_exception_with(d)
			_open.remove_at(i)
	if door != null and (not is_instance_valid(door) or _passable(door) or door.global_position.distance_to(here) > 2.2):
		door = null
	if not moving:
		return
	var dir: Vector3 = heading if heading != Vector3.ZERO else -_root.global_basis.z
	var from: Vector3 = here + Vector3.UP * EYE
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * _tuning.door_reach, _root.collision_mask, ignored)
	var hit: Dictionary = _root.get_world_3d().direct_space_state.intersect_ray(q)
	var found: Node3D = _door_of(hit.get("collider") as Node3D)
	for i: int in _root.get_slide_collision_count():
		if found == null:
			found = _door_of(_root.get_slide_collision(i).get_collider() as Node3D)
	if found == null:
		if hit.is_empty():
			door = null
		return
	if _passable(found):
		var body: PhysicsBody3D = found as PhysicsBody3D
		if body != null and not _open.has(body):
			_open.append(body)
			_root.add_collision_exception_with(body)
	else:
		door = found


## Battant de maison, ou planches d'une barricade ; null pour le reste.
static func _door_of(n: Node3D) -> Node3D:
	if n is HouseDoor or (n != null and n.get_parent() is FrontDoor):
		return n
	return null


## Sorti d'un gond, personne ne peut l'ouvrir : il se glisse derrière, comme les créatures.
func _passable(n: Node3D) -> bool:
	var leaf: HouseDoor = n as HouseDoor
	return leaf != null and (leaf.fixed or leaf.angle >= deg_to_rad(_tuning.door_open_angle))
