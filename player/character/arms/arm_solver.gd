class_name ArmSolver
extends RefCounted
## IK analytique d'un bras (épaule, bras, avant-bras, poignet), par-dessus la pose courante.
## Le TwoBoneIK3D de Godot 4.7 ne convient pas ici : il lui faut des nœuds cibles, il n'oriente pas la
## main, n'aide pas de l'épaule et ne laisse pas l'animation intacte quand la cible est la pose animée.
## Ici, une cible égale à la pose animée (k = 0) redonne exactement l'animation.

var shoulder: int
var upper: int
var lower: int
var wrist: int
var upper_len: float
var lower_len: float
var out_x: float


static func create(sk: Skeleton3D, side: String) -> ArmSolver:
	var s := ArmSolver.new()
	s.shoulder = sk.find_bone("Shoulder." + side)
	s.upper = sk.find_bone("UpperArm." + side)
	s.lower = sk.find_bone("LowerArm." + side)
	s.wrist = sk.find_bone("Wrist." + side)
	s.upper_len = sk.get_bone_rest(s.lower).origin.length()
	s.lower_len = sk.get_bone_rest(s.wrist).origin.length()
	s.out_x = -1.0 if side == "R" else 1.0  # Extérieur du corps, x du squelette (+z avant).
	return s


func length() -> float:
	return upper_len + lower_len


## Place le poignet en target (repère du squelette). pivot : point de la main (repère du poignet) qui
## reste à sa place si l'orientation doit être limitée. k : part du style (coude, épaule, butées).
func solve(sk: Skeleton3D, target: Transform3D, pivot: Vector3, k: float, cfg: ArmTuning) -> void:
	_help_shoulder(sk, target.origin, k, cfg)
	var root: Vector3 = sk.get_bone_global_pose(upper).origin
	var elbow0: Vector3 = sk.get_bone_global_pose(lower).origin
	var anchor: Vector3 = target * pivot
	var elbow: Vector3 = elbow0
	for i: int in 3:
		target.origin = _reachable(root, target.origin, k, cfg)
		elbow = _elbow(root, elbow0, target.origin, k, cfg)
		var limited: Basis = _limit_wrist(target.basis, target.origin - elbow, k, cfg)
		if limited.is_equal_approx(target.basis):
			break
		target = Transform3D(limited, anchor - limited * pivot)
	_swing(sk, upper, elbow0 - root, elbow - root)
	var hand: Transform3D = sk.get_bone_global_pose(wrist)
	_swing(sk, lower, hand.origin - elbow, target.origin - elbow)
	_twist(sk, target.basis, (target.origin - elbow).normalized(), cfg.forearm_twist * k)
	sk.set_bone_global_pose(wrist, Transform3D(target.basis, sk.get_bone_global_pose(wrist).origin))


## Clavicule tournée vers une cible lointaine (un peu plus d'allonge, épaule vivante).
func _help_shoulder(sk: Skeleton3D, goal: Vector3, k: float, cfg: ArmTuning) -> void:
	if shoulder < 0:
		return
	var g: Transform3D = sk.get_bone_global_pose(shoulder)
	var joint: Vector3 = sk.get_bone_global_pose(upper).origin
	var d: Vector3 = goal - joint
	var amount: float = smoothstep(cfg.shoulder_from, cfg.shoulder_to, d.length() / length()) * k
	var cur: Vector3 = joint - g.origin
	var axis: Vector3 = cur.cross(d)
	if amount <= 0.0001 or axis.length_squared() < 1e-10:
		return
	var angle: float = minf(deg_to_rad(cfg.shoulder_max), cur.angle_to(d)) * amount
	sk.set_bone_global_pose(shoulder, Transform3D(Basis(axis.normalized(), angle) * g.basis, g.origin))


func _reachable(root: Vector3, goal: Vector3, k: float, cfg: ArmTuning) -> Vector3:
	var d: Vector3 = goal - root
	var r: float = maxf(d.length() / length(), 0.0001)
	var soft: float = r
	if r > cfg.soft_reach:
		var room: float = 0.999 - cfg.soft_reach
		soft = cfg.soft_reach + room * (1.0 - exp(-(r - cfg.soft_reach) / room))
	var used: float = clampf(lerpf(minf(r, 0.9999), soft, k), absf(upper_len - lower_len) / length() + 0.05, 0.9999)
	return root + d * (used / r)


func _elbow(root: Vector3, elbow0: Vector3, goal: Vector3, k: float, cfg: ArmTuning) -> Vector3:
	var d: float = maxf(goal.distance_to(root), 0.001)
	var n: Vector3 = (goal - root) / d
	var hint := Vector3(cfg.elbow_hint.x * out_x, cfg.elbow_hint.y, -cfg.elbow_hint.z)
	var pole: Vector3 = _flat(elbow0 - root, n).lerp(_flat(hint, n), k)
	pole = _flat(pole, n)
	var c: float = clampf((upper_len * upper_len + d * d - lower_len * lower_len) / (2.0 * upper_len * d), -1.0, 1.0)
	return root + n * (upper_len * c) + pole * (upper_len * sqrt(1.0 - c * c))


static func _flat(v: Vector3, n: Vector3) -> Vector3:
	var p: Vector3 = v - n * v.dot(n)
	return p.normalized() if p.length_squared() > 1e-8 else Vector3.ZERO


static func _limit_wrist(basis: Basis, forearm: Vector3, k: float, cfg: ArmTuning) -> Basis:
	var hand: Vector3 = basis.y.normalized()
	var over: float = hand.angle_to(forearm) - deg_to_rad(cfg.wrist_max)
	var axis: Vector3 = hand.cross(forearm)
	if over <= 0.001 or k <= 0.001 or axis.length_squared() < 1e-8:
		return basis
	return Basis(axis.normalized(), over * k) * basis


static func _swing(sk: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> void:
	if from.length_squared() < 1e-10 or to.length_squared() < 1e-10:
		return
	var g: Transform3D = sk.get_bone_global_pose(bone)
	sk.set_bone_global_pose(bone, Transform3D(Basis(Quaternion(from.normalized(), to.normalized())) * g.basis, g.origin))


func _twist(sk: Skeleton3D, hand: Basis, axis: Vector3, share: float) -> void:
	if share <= 0.0001:
		return
	var carried: Basis = sk.get_bone_global_pose(wrist).basis.orthonormalized()
	var q: Quaternion = (hand * carried.inverse()).get_rotation_quaternion()
	var angle: float = wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)
	var g: Transform3D = sk.get_bone_global_pose(lower)
	sk.set_bone_global_pose(lower, Transform3D(Basis(axis, angle * share) * g.basis, g.origin))
