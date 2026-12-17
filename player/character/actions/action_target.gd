class_name ActionTarget
extends RefCounted
## Cible d'une action : un repère du monde attaché à l'objet touché (il suit une porte qui s'ouvre).
## Chaque machine le retrouve seule depuis le point diffusé (at) : GripPoint de l'objet s'il en a,
## sinon le point lui-même, orienté par la surface touchée, sinon face au joueur.

## Marge au-delà du point visé pour retrouver l'objet derrière (m).
const PROBE := 0.3

var style: ActionKey.Style = ActionKey.Style.NEUTRAL
var _node: Node3D
var _attached: bool = false
var _local := Transform3D.IDENTITY
var _last := Transform3D.IDENTITY


## Cible au point du monde, vue depuis eye ; exclude : corps du joueur.
static func at(world: World3D, eye: Vector3, point: Vector3, exclude: Array[RID] = []) -> ActionTarget:
	var t := ActionTarget.new()
	var dir: Vector3 = (point - eye).normalized() if point.distance_to(eye) > 0.001 else Vector3.FORWARD
	t._last = facing(point, dir)
	if world == null:
		return t
	var hit: Dictionary = _ray(world.direct_space_state, eye, point + dir * PROBE, exclude)
	if hit.is_empty() or (hit["position"] as Vector3).distance_to(point) > PROBE:
		return t
	var body: Node3D = hit["collider"] as Node3D
	if body == null:
		return t
	var normal: Vector3 = hit["normal"]
	if Vector2(normal.x, normal.z).length() > 0.3:
		t._last = facing(point, -normal)
	var g: GripPoint = _grip_of(body, eye, point)
	if g != null:
		t.style = g.style
		t._last = facing(g.global_position, dir) if g.face_user else g.global_transform.orthonormalized()
	t._node = body
	t._attached = true
	t._local = body.global_transform.affine_inverse() * t._last
	return t


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var ex: Array[RID] = exclude.duplicate()
	for i: int in 6:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1 | Interactable.LAYER, ex)
		q.collide_with_areas = true
		var hit: Dictionary = space.intersect_ray(q)
		# Une zone sans interaction n'est pas un objet.
		if hit.is_empty() or not hit["collider"] is Area3D or Interactable.of(hit["collider"]) != null:
			return hit
		ex.append(hit["rid"])
	return {}


static func _grip_of(body: Node3D, eye: Vector3, point: Vector3) -> GripPoint:
	var best: GripPoint = null
	var best_d: float = INF
	for n: Node in body.get_children():
		var g: GripPoint = n as GripPoint
		if g == null:
			continue
		var d: float = g.global_position.distance_to(point)
		if not g.face_user and (eye - g.global_position).dot(g.global_basis.z) < 0.0:
			d += 100.0  # De l'autre côté.
		if d < best_d:
			best_d = d
			best = g
	return best


## Repère au point, -z vers dir (à plat si dir est presque verticale), y vers le haut.
static func facing(point: Vector3, dir: Vector3) -> Transform3D:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.05:
		flat = Vector3.FORWARD
	return Transform3D(Basis.looking_at(flat.normalized(), Vector3.UP), point)


## L'objet visé a disparu (ramassé, monde changé).
func lost() -> bool:
	return _attached and (not is_instance_valid(_node) or not _node.is_inside_tree())


## Repère actuel (le dernier connu si l'objet n'est plus là).
func xf() -> Transform3D:
	if _attached and not lost():
		_last = (_node.global_transform * _local).orthonormalized()
	return _last
