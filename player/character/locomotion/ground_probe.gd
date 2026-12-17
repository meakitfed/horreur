class_name GroundProbe
extends RefCounted
## Sol sous un pied : deux rayons (talon, plante). Sur une pente, le pied s'incline ; sur une marche ou
## un rebord, il se pose à plat sur le plus haut des deux. Les escaliers des maisons n'ont qu'une rampe
## de collision : leur corps porte la meta « steps » [x du bas, sens, giron, hauteur du bas, hauteur
## d'une marche, nombre de marches] (repère du corps), qui donne la vraie hauteur des marches.

const FLAT := 0.995

var height: float = 0.0
var normal := Vector3.UP
var hit: bool = false
## Point du plan du sol trouvé (avec normal) : height_at() en donne la hauteur ailleurs.
var point := Vector3.ZERO
## Rayons lancés (mesure).
var rays: int = 0

var _set: LocomotionSettings
var _query := PhysicsRayQueryParameters3D.new()
var _normal := Vector3.UP


func _init(p_settings: LocomotionSettings) -> void:
	_set = p_settings
	_query.collision_mask = p_settings.ground_mask


func exclude(body: CollisionObject3D) -> void:
	_query.exclude = [body.get_rid()]


## heel, ball : points du monde (xz) ; base_y : hauteur des pieds du joueur, gardée faute de sol.
func probe(space: PhysicsDirectSpaceState3D, heel: Vector3, ball: Vector3, base_y: float) -> void:
	var a: float = _ray(space, heel, base_y)
	var na: Vector3 = _normal
	var b: float = _ray(space, ball, base_y)
	var nb: Vector3 = _normal
	hit = not (is_nan(a) and is_nan(b))
	normal = Vector3.UP
	if not hit:
		height = base_y
	elif is_nan(a) or is_nan(b):
		height = b if is_nan(a) else a
	if not hit or is_nan(a) or is_nan(b):
		point = Vector3(heel.x, height, heel.z)
		return
	if na.y < FLAT and nb.y < FLAT and na.dot(nb) > 0.98 and na.y > cos(deg_to_rad(_set.max_slope)):
		normal = (na + nb).normalized()
		point = Vector3((heel.x + ball.x) * 0.5, (a + b) * 0.5, (heel.z + ball.z) * 0.5)
		height = point.y
	else:
		height = maxf(a, b)
		point = Vector3(heel.x, height, heel.z)


## Hauteur du plan trouvé à la verticale de at.
func height_at(at: Vector3) -> float:
	return point.y - (normal.x * (at.x - point.x) + normal.z * (at.z - point.z)) / normal.y


func _ray(space: PhysicsDirectSpaceState3D, at: Vector3, base_y: float) -> float:
	rays += 1
	_query.from = Vector3(at.x, base_y + _set.ray_up, at.z)
	_query.to = Vector3(at.x, base_y - _set.ray_down, at.z)
	var r: Dictionary = space.intersect_ray(_query)
	_normal = Vector3.UP
	if r.is_empty() or (r["normal"] as Vector3).y < 0.3:
		return NAN
	var body: Node3D = r["collider"] as Node3D
	var p: Vector3 = r["position"]
	if body != null and body.has_meta(&"steps"):
		return _tread(body, p, body.get_meta(&"steps"))
	_normal = r["normal"]
	return p.y


func _tread(body: Node3D, p: Vector3, s: PackedFloat32Array) -> float:
	var local: Vector3 = body.global_transform.affine_inverse() * p
	var k: int = clampi(floori((local.x - s[0]) * s[1] / s[2]) + 1, 0, int(s[5]))
	return (body.global_transform * Vector3(local.x, s[3] + k * s[4], local.z)).y
