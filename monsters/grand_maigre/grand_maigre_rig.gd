@tool
class_name GrandMaigreRig
extends Node3D
## Modèle procédural de la créature : construit le Skeleton3D, le maillage skinné
## (peau, os saillants, dents, griffes, yeux) et résout une GrandMaigrePose
## (IK deux os des membres, courbes de la colonne et du cou) en poses d'os.
## @tool : la créature est visible dans l'éditeur, dans une pose de repos.

const ARM_UP_LEN: float = 1.05
const ARM_LOW_LEN: float = 1.1
const HAND_LEN: float = 0.26
const FINGER_LEN: float = 0.17
const THIGH_LEN: float = 0.95
const SHIN_LEN: float = 1.0
const FOOT_LEN: float = 0.5
const HEAD_LEN: float = 0.42
const PELVIS_LEN: float = 0.35

const SKIN_COLOR := Color(0.71, 0.69, 0.65)
const SKIN_DARK := Color(0.46, 0.43, 0.41)
const EXTREMITY := Color(0.2, 0.18, 0.18)
const CLAW_COLOR := Color(0.05, 0.045, 0.045)
const TOOTH_COLOR := Color(0.78, 0.72, 0.56)
const GUM_COLOR := Color(0.36, 0.16, 0.16)

## Intensité de la lueur des yeux (reflet animal dans la lampe).
@export_range(0.0, 8.0) var eye_glow: float = 0.6:
	set(value):
		eye_glow = value
		if _eye_material != null:
			_eye_material.emission_energy_multiplier = value

var skeleton: Skeleton3D

var _names: PackedStringArray = []
var _parents: PackedInt32Array = []
var _rest_head: PackedVector3Array = []
var _rest_tail: PackedVector3Array = []
var _rest_frame: Array[Basis] = []
var _rest_len: PackedFloat32Array = []
var _global: Array[Transform3D] = []

var _b_pelvis: int = -1
var _b_spine1: int = -1
var _b_spine2: int = -1
var _b_chest: int = -1
var _b_neck1: int = -1
var _b_neck2: int = -1
var _b_head: int = -1
var _b_jaw: int = -1
## Par membre (ARM_L, ARM_R, LEG_L, LEG_R) : [racine courte, haut, bas, extrémité].
var _limb_bones: Array[PackedInt32Array] = []
## Par bras : 3 doigts x 2 phalanges.
var _finger_bones: Array[PackedInt32Array] = []

var _skin_st: SurfaceTool
var _eye_st: SurfaceTool
var _skin_count: int = 0
var _eye_count: int = 0
var _eye_material: StandardMaterial3D
var _built: bool = false


func _ready() -> void:
	build()
	apply_pose(GrandMaigrePose.make_default(), 0.0)


func build() -> void:
	if _built:
		return
	_built = true
	skeleton = Skeleton3D.new()
	skeleton.name = &"Skeleton3D"
	add_child(skeleton)
	_define_bones()
	for i: int in _names.size():
		skeleton.add_bone(_names[i])
	for i: int in _names.size():
		var rest_local := Transform3D(Basis(), _rest_head[i])
		if _parents[i] >= 0:
			skeleton.set_bone_parent(i, _parents[i])
			rest_local.origin = _rest_head[i] - _rest_head[_parents[i]]
		skeleton.set_bone_rest(i, rest_local)
	skeleton.reset_bone_poses()
	_global.resize(_names.size())

	var skin := Skin.new()
	for i: int in _names.size():
		skin.add_named_bind(_names[i], Transform3D(Basis(), -_rest_head[i]))

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = &"Body"
	mesh_instance.mesh = _build_mesh()
	mesh_instance.skin = skin
	mesh_instance.skeleton = NodePath("..")
	# Le maillage skinné se déforme bien au-delà de sa boîte de repos (dressé, bras tendus).
	mesh_instance.custom_aabb = AABB(Vector3(-3.5, -1.0, -4.0), Vector3(7.0, 5.5, 8.0))
	skeleton.add_child(mesh_instance)


## Position monde de la base du crâne.
func get_head_global_position() -> Vector3:
	if skeleton == null:
		return global_position
	return skeleton.global_transform * _global[_b_head].origin


## Point situé au milieu du crâne (yeux), en coordonnées monde.
func get_eye_global_position() -> Vector3:
	if skeleton == null:
		return global_position + Vector3.UP * 1.3
	return skeleton.global_transform * _pose_point(_b_head, Vector3(0.0, HEAD_LEN * 0.55, 0.0))


## Position monde d'une extrémité de membre (indices de GrandMaigrePose).
func get_limb_tip_global_position(limb: int) -> Vector3:
	var bones: PackedInt32Array = _limb_bones[limb]
	return skeleton.global_transform * _pose_point(bones[3], Vector3(0.0, _rest_len[bones[3]], 0.0))


## Point exprimé dans le repère de repos d'un os (Y le long de l'os), ramené dans sa pose actuelle.
func _pose_point(bone: int, rest_local: Vector3) -> Vector3:
	return _global[bone] * (_rest_frame[bone] * rest_local)


# --------------------------------------------------------------------------- squelette

func _define_bones() -> void:
	_b_pelvis = _def(&"pelvis", -1, Vector3(0, 1.1, 0.75), Vector3(0, 1.12, 0.4))
	_b_spine1 = _def(&"spine_1", _b_pelvis, Vector3(0, 1.12, 0.4), Vector3(0, 1.16, 0.05))
	_b_spine2 = _def(&"spine_2", _b_spine1, Vector3(0, 1.16, 0.05), Vector3(0, 1.2, -0.3))
	_b_chest = _def(&"chest", _b_spine2, Vector3(0, 1.2, -0.3), Vector3(0, 1.24, -0.72))
	_b_neck1 = _def(&"neck_1", _b_chest, Vector3(0, 1.24, -0.72), Vector3(0, 1.26, -0.97))
	_b_neck2 = _def(&"neck_2", _b_neck1, Vector3(0, 1.26, -0.97), Vector3(0, 1.28, -1.22))
	_b_head = _def(&"head", _b_neck2, Vector3(0, 1.28, -1.22), Vector3(0, 1.28, -1.22 - HEAD_LEN))
	_b_jaw = _def(&"jaw", _b_head, Vector3(0, 1.22, -1.27), Vector3(0, 1.17, -1.6))

	_limb_bones.clear()
	_finger_bones.clear()
	for side: int in [-1, 1]:
		var sf: float = float(side)
		var suffix: String = "_l" if side < 0 else "_r"
		var y: float = 1.22
		var z: float = -0.64
		var clav: int = _def(StringName("clavicle" + suffix), _b_chest, Vector3(sf * 0.05, y, z), Vector3(sf * 0.22, y, z))
		var x0: float = sf * 0.22
		var up: int = _def(StringName("arm_up" + suffix), clav, Vector3(x0, y, z), Vector3(x0 + sf * ARM_UP_LEN, y, z))
		var x1: float = x0 + sf * ARM_UP_LEN
		var low: int = _def(StringName("arm_low" + suffix), up, Vector3(x1, y, z), Vector3(x1 + sf * ARM_LOW_LEN, y, z))
		var x2: float = x1 + sf * ARM_LOW_LEN
		var hand: int = _def(StringName("hand" + suffix), low, Vector3(x2, y, z), Vector3(x2 + sf * HAND_LEN, y, z))
		_limb_bones.append(PackedInt32Array([clav, up, low, hand]))
		var x3: float = x2 + sf * HAND_LEN
		var fingers := PackedInt32Array()
		for f: int in [-1, 0, 1]:
			var fz: float = z + float(f) * 0.045
			var tag: String = suffix + str(f + 1)
			var f1: int = _def(StringName("finger_a" + tag), hand, Vector3(x3, y, fz), Vector3(x3 + sf * FINGER_LEN, y, fz))
			var f2: int = _def(StringName("finger_b" + tag), f1, Vector3(x3 + sf * FINGER_LEN, y, fz), Vector3(x3 + sf * FINGER_LEN * 2.0, y, fz))
			fingers.append(f1)
			fingers.append(f2)
		_finger_bones.append(fingers)
	for side: int in [-1, 1]:
		var sf: float = float(side)
		var suffix: String = "_l" if side < 0 else "_r"
		var y: float = 1.05
		var z: float = 0.55
		var x0: float = sf * 0.17
		var thigh: int = _def(StringName("thigh" + suffix), _b_pelvis, Vector3(x0, y, z), Vector3(x0 + sf * THIGH_LEN, y, z))
		var x1: float = x0 + sf * THIGH_LEN
		var shin: int = _def(StringName("shin" + suffix), thigh, Vector3(x1, y, z), Vector3(x1 + sf * SHIN_LEN, y, z))
		var x2: float = x1 + sf * SHIN_LEN
		var foot: int = _def(StringName("foot" + suffix), shin, Vector3(x2, y, z), Vector3(x2 + sf * FOOT_LEN, y, z))
		_limb_bones.append(PackedInt32Array([thigh, thigh, shin, foot]))


func _def(bone_name: StringName, parent: int, head: Vector3, tail: Vector3) -> int:
	_names.append(bone_name)
	_parents.append(parent)
	_rest_head.append(head)
	_rest_tail.append(tail)
	_rest_len.append(head.distance_to(tail))
	_rest_frame.append(_frame(tail - head, _hint_for(tail - head)))
	return _names.size() - 1


## Repère d'os : Y le long de l'os, Z vers « hint » (dos, dessus de la main...).
static func _frame(dir: Vector3, hint: Vector3) -> Basis:
	var y: Vector3 = dir.normalized()
	var z: Vector3 = hint - y * hint.dot(y)
	if z.length_squared() < 1e-6:
		z = Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		z = z - y * z.dot(y)
	z = z.normalized()
	var x: Vector3 = y.cross(z)
	return Basis(x, y, z)


## Vecteur « dos » continu pour la colonne et le cou, quelle que soit leur inclinaison.
static func _hint_for(dir: Vector3) -> Vector3:
	var d: Vector3 = dir.normalized()
	return Vector3.UP + Vector3.BACK * maxf(d.y, 0.0) * 2.0 + Vector3.FORWARD * maxf(-d.y, 0.0) * 2.0


# --------------------------------------------------------------------------- résolution de pose

func apply_pose(p: GrandMaigrePose, time: float) -> void:
	if skeleton == null:
		return
	# Colonne : courbe de Bézier quadratique hanches -> base du cou.
	var s_points: Array[Vector3] = []
	for s: float in [0.0, 0.35, 0.68, 1.0]:
		s_points.append(p.stop(p.core if s == 0.0 else s_points[-1], MonsterIK.bezier(p.hip, p.spine_ctrl, p.chest_top, s), 0.15))
	var tan0: Vector3 = (p.spine_ctrl - p.hip).normalized()
	var hip: Vector3 = s_points[0]
	var chest_top: Vector3 = s_points[3]
	var pelvis_head: Vector3 = p.stop(hip, hip - tan0 * PELVIS_LEN)
	_set_bone(_b_pelvis, pelvis_head, hip, _rolled_hint(hip - pelvis_head, 0.0))
	_set_bone(_b_spine1, s_points[0], s_points[1], _rolled_hint(s_points[1] - s_points[0], p.spine_roll * 0.33))
	_set_bone(_b_spine2, s_points[1], s_points[2], _rolled_hint(s_points[2] - s_points[1], p.spine_roll * 0.7))
	_set_bone(_b_chest, s_points[2], s_points[3], _rolled_hint(s_points[3] - s_points[2], p.spine_roll))

	var chest_dir: Vector3 = (s_points[3] - s_points[2]).normalized()
	var fc: Basis = _frame(chest_dir, _rolled_hint(chest_dir, p.spine_roll))
	var pelvis_dir: Vector3 = tan0
	var fp: Basis = _frame(pelvis_dir, _hint_for(pelvis_dir))
	var pelvis_mid: Vector3 = (pelvis_head + hip) * 0.5

	# Cou et tête.
	var n_mid: Vector3 = p.stop(chest_top, MonsterIK.bezier(chest_top, p.neck_ctrl, p.head_pos, 0.5))
	var head_pos: Vector3 = p.stop(n_mid, p.head_pos)
	_set_bone(_b_neck1, chest_top, n_mid, _hint_for(n_mid - chest_top))
	_set_bone(_b_neck2, n_mid, head_pos, _hint_for(head_pos - n_mid))
	var look: Vector3 = p.head_dir.normalized()
	var head_up: Vector3 = Vector3.UP.rotated(look, p.head_roll) if absf(look.y) < 0.98 else Vector3.BACK
	_set_bone(_b_head, head_pos, head_pos + look * HEAD_LEN, head_up)
	var fh: Basis = _frame(look, head_up)
	var hinge: Vector3 = p.stop(head_pos, head_pos + fh.y * 0.05 - fh.z * 0.06)
	var jaw_angle: float = -(0.15 + p.jaw_open * 0.95)
	var jaw_dir: Vector3 = fh.y.rotated(fh.x, jaw_angle)
	_set_bone(_b_jaw, hinge, hinge + jaw_dir * _rest_len[_b_jaw], fh.z.rotated(fh.x, jaw_angle))

	# Membres.
	for limb: int in 4:
		var bones: PackedInt32Array = _limb_bones[limb]
		var is_arm: bool = limb < 2
		var sf: float = -1.0 if limb % 2 == 0 else 1.0
		var root: Vector3
		if is_arm:
			var clav_head: Vector3 = p.stop(s_points[2], chest_top - chest_dir * 0.14 + fc.x * sf * 0.05)
			root = p.stop(clav_head, chest_top - chest_dir * 0.12 + fc.x * sf * 0.2)
			_set_bone(bones[0], clav_head, root, fc.z)
		else:
			root = p.stop(pelvis_head, pelvis_mid + fp.x * sf * 0.17 - fp.z * 0.04)
		var end_dir: Vector3 = p.limb_end_dir[limb].normalized()
		var end_len: float = HAND_LEN if is_arm else FOOT_LEN
		var l1: float = ARM_UP_LEN if is_arm else THIGH_LEN
		var l2: float = ARM_LOW_LEN if is_arm else SHIN_LEN
		var end_tip: Vector3 = p.limb_target[limb]
		var wrist_goal: Vector3 = end_tip - end_dir * end_len
		var pole: Vector3 = p.limb_pole[limb]
		var elbow: Vector3 = p.stop(root, MonsterIK.two_bone_ik(root, wrist_goal, l1, l2, pole))
		var wrist: Vector3 = p.stop(elbow, elbow + (wrist_goal - elbow).limit_length(l2))
		_set_bone(bones[1], root, elbow, pole)
		_set_bone(bones[2], elbow, wrist, pole)
		var tip: Vector3 = p.stop(wrist, wrist + end_dir * end_len)
		var end_hint: Vector3 = Vector3.UP if absf(end_dir.y) < 0.95 else -chest_dir
		_set_bone(bones[3], wrist, tip, end_hint)
		if is_arm:
			_pose_fingers(limb, tip, _frame(end_dir, end_hint), p, time)

	GrandMaigreBones.write(skeleton, _global, _parents)


func _pose_fingers(arm: int, knuckle: Vector3, fh: Basis, p: GrandMaigrePose, time: float) -> void:
	var fingers: PackedInt32Array = _finger_bones[arm]
	var curl: float = p.finger_curl[arm]
	for f: int in 3:
		var fi: float = float(f - 1)
		# Petit tremblement nerveux propre à chaque doigt.
		var twitch: float = sin(time * 23.0 + float(f) * 2.1 + float(arm) * 5.3) * 0.05 + sin(time * 7.3 + float(f)) * 0.04
		var base: Vector3 = fh.y.rotated(fh.z, fi * p.finger_spread * (1.0 - curl * 0.6))
		var a1: float = lerpf(1.0, -0.9, curl) + twitch
		var a2: float = lerpf(-0.9, -1.3, curl) - twitch * 0.5
		var d1: Vector3 = base * cos(a1) + fh.z * sin(a1)
		var d2: Vector3 = base * cos(a1 + a2) + fh.z * sin(a1 + a2)
		var mid: Vector3 = p.stop(knuckle, knuckle + d1 * FINGER_LEN, 0.02)
		_set_bone(fingers[f * 2], knuckle, mid, fh.z)
		_set_bone(fingers[f * 2 + 1], mid, p.stop(mid, mid + d2 * FINGER_LEN, 0.02), fh.z)


func _set_bone(bone: int, head: Vector3, tail: Vector3, hint: Vector3) -> void:
	var dir: Vector3 = tail - head
	var length: float = dir.length()
	if length < 1e-5:
		dir = _rest_tail[bone] - _rest_head[bone]
		length = _rest_len[bone]
	var frame: Basis = _frame(dir, hint)
	var stretch: float = maxf(length / maxf(_rest_len[bone], 1e-4), 0.15)
	var b: Basis = frame * Basis.from_scale(Vector3(1.0, stretch, 1.0)) * _rest_frame[bone].transposed()
	_global[bone] = Transform3D(b, head)


func _rolled_hint(dir: Vector3, roll: float) -> Vector3:
	var hint: Vector3 = _hint_for(dir)
	if is_zero_approx(roll):
		return hint
	return hint.rotated(dir.normalized(), roll)


# --------------------------------------------------------------------------- maillage

func _build_mesh() -> ArrayMesh:
	_skin_st = SurfaceTool.new()
	_skin_st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	_skin_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_eye_st = SurfaceTool.new()
	_eye_st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	_eye_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_skin_count = 0
	_eye_count = 0

	# Torse décharné : bassin, taille creuse, cage thoracique saillante.
	_tube(_b_pelvis, [0.1, 0.13, 0.14, 0.12], SKIN_COLOR, SKIN_COLOR, Vector2(1.15, 0.85), 14, 6, 0.0, 0.0)
	_ellipsoid(_b_pelvis, Vector3(0, 0.04, 0.0), Vector3(0.13, 0.11, 0.11), SKIN_COLOR, -1)
	_tube(_b_spine1, [0.12, 0.09, 0.1], SKIN_COLOR, SKIN_COLOR, Vector2(1.0, 0.9), 14, 6, 0.06, 0.0)
	_tube(_b_spine2, [0.1, 0.13, 0.16], SKIN_COLOR, SKIN_COLOR, Vector2(0.95, 1.05), 16, 10, 0.06, 0.1)
	_tube(_b_chest, [0.16, 0.185, 0.17, 0.11], SKIN_COLOR, SKIN_COLOR, Vector2(0.88, 1.15), 16, 12, 0.06, 0.12)
	_tube(_b_neck1, [0.08, 0.06, 0.055], SKIN_COLOR, SKIN_COLOR, Vector2(0.9, 1.0), 10, 5, 0.08, 0.0)
	_tube(_b_neck2, [0.055, 0.05, 0.06], SKIN_COLOR, SKIN_COLOR, Vector2(0.9, 1.0), 10, 5, 0.05, 0.0)
	# Vertèbres qui percent la peau du dos et du cou.
	for bone: int in [_b_spine1, _b_spine2, _b_chest, _b_neck1, _b_neck2]:
		var length: float = _rest_len[bone]
		var count: int = maxi(2, int(length / 0.085))
		for k: int in count:
			var along: float = (float(k) + 0.5) / float(count) * length
			var radius: float = 0.1 if bone != _b_neck1 and bone != _b_neck2 else 0.05
			if bone == _b_chest:
				radius = 0.17
			_cone(bone, Vector3(0, along, radius * 0.9), Vector3(0, -0.3, 1.0), 0.022, 0.05, SKIN_COLOR.lerp(SKIN_DARK, 0.3))

	# Crâne allongé sans orbites visibles, museau et mâchoire.
	_tube(_b_head, [0.075, 0.11, 0.12, 0.112, 0.09, 0.06, 0.035], SKIN_COLOR.lightened(0.08), SKIN_DARK, Vector2(0.82, 1.0), 14, 10, 0.05, 0.0, true)
	_tube(_b_jaw, [0.05, 0.055, 0.045, 0.028], GUM_COLOR.lerp(SKIN_DARK, 0.5), SKIN_DARK, Vector2(1.3, 0.55), 10, 6, 0.0, 0.0, true)
	for side: int in [-1, 1]:
		var sf: float = float(side)
		# Orbites sombres et creuses, petits yeux luisants au fond.
		_ellipsoid(_b_head, Vector3(sf * 0.06, 0.2, 0.045), Vector3(0.035, 0.03, 0.025), Color(0.06, 0.05, 0.05), -1)
		_ellipsoid(_b_head, Vector3(sf * 0.072, 0.21, 0.048), Vector3(0.012, 0.012, 0.012), Color.WHITE, -1, true)
		for k: int in 6:
			var along: float = 0.17 + float(k) * 0.04
			var x: float = sf * lerpf(0.07, 0.03, float(k) / 5.0)
			_cone(_b_head, Vector3(x, along, -0.085), Vector3(0, 0.15, -1.0), 0.011, 0.045 + 0.02 * float(k % 2), TOOTH_COLOR)
			var jaw_along: float = 0.06 + float(k) * 0.042
			var jx: float = sf * lerpf(0.06, 0.025, float(k) / 5.0)
			_cone(_b_jaw, Vector3(jx, jaw_along, 0.02), Vector3(0, 0.1, 1.0), 0.01, 0.04 + 0.02 * float((k + 1) % 2), TOOTH_COLOR)

	# Membres trop longs, articulations noueuses, extrémités noircies.
	for limb: int in 4:
		var bones: PackedInt32Array = _limb_bones[limb]
		if limb < 2:
			_tube(bones[0], [0.05, 0.06], SKIN_COLOR, SKIN_COLOR, Vector2(1, 1), 8, 3, 0.04, 0.0)
			_ellipsoid(bones[1], Vector3(0, 0.0, 0), Vector3(0.075, 0.075, 0.075), SKIN_COLOR, -1)
			_tube(bones[1], [0.065, 0.05, 0.04, 0.046], SKIN_COLOR, SKIN_COLOR.lerp(SKIN_DARK, 0.3), Vector2(1, 1), 10, 6, 0.0, 0.0)
			_ellipsoid(bones[2], Vector3.ZERO, Vector3(0.05, 0.05, 0.05), SKIN_COLOR.lerp(SKIN_DARK, 0.3), bones[1])
			_tube(bones[2], [0.044, 0.034, 0.028, 0.03], SKIN_COLOR.lerp(SKIN_DARK, 0.3), SKIN_DARK, Vector2(1, 1), 10, 6, 0.0, 0.0)
			_ellipsoid(bones[3], Vector3.ZERO, Vector3(0.036, 0.036, 0.036), SKIN_DARK, bones[2])
			_tube(bones[3], [0.03, 0.04, 0.034], SKIN_DARK, EXTREMITY, Vector2(1.5, 0.6), 10, 4, 0.0, 0.0)
			var fingers: PackedInt32Array = _finger_bones[limb]
			for f: int in 3:
				_ellipsoid(fingers[f * 2], Vector3.ZERO, Vector3(0.021, 0.021, 0.021), EXTREMITY, bones[3])
				_tube(fingers[f * 2], [0.017, 0.013], EXTREMITY, EXTREMITY, Vector2(1, 1), 6, 3, 0.0, 0.0)
				_ellipsoid(fingers[f * 2 + 1], Vector3.ZERO, Vector3(0.015, 0.015, 0.015), EXTREMITY, fingers[f * 2])
				_tube(fingers[f * 2 + 1], [0.013, 0.008], EXTREMITY, CLAW_COLOR, Vector2(1, 1), 6, 3, 0.0, 0.0)
				_cone(fingers[f * 2 + 1], Vector3(0, FINGER_LEN * 0.95, 0), Vector3(0, 1.0, -0.25), 0.009, 0.075, CLAW_COLOR)
		else:
			_ellipsoid(bones[1], Vector3(0, 0.02, 0), Vector3(0.1, 0.095, 0.095), SKIN_COLOR, _b_pelvis)
			_tube(bones[1], [0.088, 0.07, 0.05, 0.056], SKIN_COLOR, SKIN_COLOR.lerp(SKIN_DARK, 0.25), Vector2(1, 1), 12, 6, 0.0, 0.0)
			_ellipsoid(bones[2], Vector3.ZERO, Vector3(0.066, 0.066, 0.066), SKIN_COLOR.lerp(SKIN_DARK, 0.25), bones[1])
			_tube(bones[2], [0.05, 0.036, 0.03], SKIN_COLOR.lerp(SKIN_DARK, 0.25), SKIN_DARK, Vector2(1, 1), 10, 6, 0.0, 0.0)
			_ellipsoid(bones[3], Vector3.ZERO, Vector3(0.042, 0.042, 0.042), SKIN_DARK, bones[2])
			_tube(bones[3], [0.032, 0.026, 0.036], SKIN_DARK, EXTREMITY, Vector2(1.3, 0.8), 8, 4, 0.0, 0.0, true)
			for toe: int in [-1, 0, 1]:
				_cone(bones[3], Vector3(float(toe) * 0.025, FOOT_LEN * 0.92, 0.0), Vector3(float(toe) * 0.35, 1.0, -0.5), 0.012, 0.09, CLAW_COLOR)

	var mesh := ArrayMesh.new()
	_skin_st.generate_tangents()
	_skin_st.commit(mesh)
	_eye_st.generate_tangents()
	_eye_st.commit(mesh)
	mesh.surface_set_material(0, _make_skin_material())
	mesh.surface_set_material(1, _make_eye_material())
	return mesh


## Tube le long d'un os (dans son repère de repos). radii : profil de rayon du début à la fin.
## blend : fraction de longueur où la peau se mélange avec l'os parent (jointure lisse).
func _tube(bone: int, radii: PackedFloat32Array, col_a: Color, col_b: Color, ellipse: Vector2, sides: int, rings: int,
		blend: float, ribs: float, cap_end: bool = false) -> void:
	var frame: Basis = _rest_frame[bone]
	var head: Vector3 = _rest_head[bone]
	var length: float = _rest_len[bone]
	var parent: int = _parents[bone]
	var overlap: float = 0.02
	var start_index: int = _skin_count
	for r: int in rings + 1:
		var t: float = float(r) / float(rings)
		var along: float = lerpf(-overlap, length, t)
		var radius: float = _sample(radii, t)
		var weight_parent: float = 0.0
		if parent >= 0 and blend > 0.0:
			weight_parent = clampf(0.5 - (along / length) / blend * 0.5, 0.0, 0.85)
		for s: int in sides + 1:
			var theta: float = float(s) / float(sides) * TAU
			var cx: float = sin(theta)
			var cz: float = cos(theta)
			var rr: float = radius
			if ribs > 0.0:
				var rib_wave: float = pow(maxf(0.0, sin(along * TAU / 0.07)), 4.0)
				rr *= 1.0 + ribs * rib_wave * absf(cx) * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.75, 1.0, t))
			var local := Vector3(cx * rr * ellipse.x, along, cz * rr * ellipse.y)
			var normal := Vector3(cx / ellipse.x, 0.0, cz / ellipse.y).normalized()
			var color: Color = col_a.lerp(col_b, t)
			_add_vertex(_skin_st, head + frame * local, frame * normal, Vector2(float(s) / float(sides), along * 2.0),
					color, bone, parent, weight_parent)
	for r: int in rings:
		for s: int in sides:
			var a: int = start_index + r * (sides + 1) + s
			var b: int = a + sides + 1
			_skin_st.add_index(a)
			_skin_st.add_index(b)
			_skin_st.add_index(a + 1)
			_skin_st.add_index(a + 1)
			_skin_st.add_index(b)
			_skin_st.add_index(b + 1)
	if cap_end:
		var tip_index: int = _skin_count
		_add_vertex(_skin_st, head + frame * Vector3(0, length + _sample(radii, 1.0) * 0.6, 0), frame * Vector3.UP,
				Vector2(0.5, length * 2.0), col_b, bone, -1, 0.0)
		var last: int = start_index + rings * (sides + 1)
		for s: int in sides:
			_skin_st.add_index(last + s)
			_skin_st.add_index(tip_index)
			_skin_st.add_index(last + s + 1)


func _ellipsoid(bone: int, center: Vector3, radii: Vector3, color: Color, blend_bone: int, eye: bool = false) -> void:
	var st: SurfaceTool = _eye_st if eye else _skin_st
	var frame: Basis = _rest_frame[bone]
	var origin: Vector3 = _rest_head[bone] + frame * center
	var rings: int = 6
	var sides: int = 10
	var start_index: int = _eye_count if eye else _skin_count
	for r: int in rings + 1:
		var phi: float = float(r) / float(rings) * PI
		for s: int in sides + 1:
			var theta: float = float(s) / float(sides) * TAU
			var unit := Vector3(sin(phi) * sin(theta), cos(phi), sin(phi) * cos(theta))
			var local := Vector3(unit.x * radii.x, unit.y * radii.y, unit.z * radii.z)
			var normal := Vector3(unit.x / radii.x, unit.y / radii.y, unit.z / radii.z).normalized()
			_add_vertex(st, origin + frame * local, frame * normal, Vector2(float(s) / float(sides), float(r) / float(rings)),
					color, bone, blend_bone, 0.5 if blend_bone >= 0 else 0.0)
	for r: int in rings:
		for s: int in sides:
			var a: int = start_index + r * (sides + 1) + s
			var b: int = a + sides + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)


## Cône (dent, griffe, vertèbre). base et dir sont exprimés dans le repère de repos de l'os.
func _cone(bone: int, base: Vector3, dir: Vector3, radius: float, length: float, color: Color) -> void:
	var frame: Basis = _rest_frame[bone]
	var origin: Vector3 = _rest_head[bone] + frame * base
	var axis: Vector3 = (frame * dir).normalized()
	var side_a: Vector3 = axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var side_b: Vector3 = axis.cross(side_a)
	var sides: int = 5
	var start_index: int = _skin_count
	for s: int in sides:
		var theta: float = float(s) / float(sides) * TAU
		var radial: Vector3 = side_a * cos(theta) + side_b * sin(theta)
		_add_vertex(_skin_st, origin + radial * radius - axis * radius, (radial + axis * 0.3).normalized(),
				Vector2(float(s) / float(sides), 0.0), color, bone, -1, 0.0)
	var tip: int = _skin_count
	_add_vertex(_skin_st, origin + axis * length, axis, Vector2(0.5, 1.0), color.lightened(0.1), bone, -1, 0.0)
	for s: int in sides:
		_skin_st.add_index(start_index + s)
		_skin_st.add_index(start_index + (s + 1) % sides)
		_skin_st.add_index(tip)


func _add_vertex(st: SurfaceTool, pos: Vector3, normal: Vector3, uv: Vector2, color: Color, bone: int,
		other_bone: int, other_weight: float) -> void:
	st.set_normal(normal)
	st.set_uv(uv)
	st.set_color(color)
	if other_bone >= 0 and other_weight > 0.0:
		st.set_bones(PackedInt32Array([bone, other_bone, 0, 0]))
		st.set_weights(PackedFloat32Array([1.0 - other_weight, other_weight, 0.0, 0.0]))
	else:
		st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
		st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
	st.add_vertex(pos)
	if st == _eye_st:
		_eye_count += 1
	else:
		_skin_count += 1


static func _sample(values: PackedFloat32Array, t: float) -> float:
	var count: int = values.size()
	if count == 1:
		return values[0]
	var f: float = clampf(t, 0.0, 1.0) * float(count - 1)
	var i: int = mini(int(f), count - 2)
	return lerpf(values[i], values[i + 1], f - float(i))


func _make_skin_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.035
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.62, 0.6, 0.6))
	ramp.set_color(1, Color(1.0, 0.98, 0.95))
	ramp.add_point(0.35, Color(0.78, 0.74, 0.74))
	var albedo := NoiseTexture2D.new()
	albedo.width = 256
	albedo.height = 256
	albedo.seamless = true
	albedo.noise = noise
	albedo.color_ramp = ramp

	var bump_noise := FastNoiseLite.new()
	bump_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bump_noise.frequency = 0.06
	bump_noise.fractal_octaves = 4
	var normal := NoiseTexture2D.new()
	normal.width = 256
	normal.height = 256
	normal.seamless = true
	normal.as_normal_map = true
	normal.bump_strength = 6.0
	normal.noise = bump_noise

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = albedo
	mat.roughness = 0.58
	mat.normal_enabled = true
	mat.normal_texture = normal
	mat.normal_scale = 0.7
	mat.rim_enabled = true
	mat.rim = 0.45
	mat.rim_tint = 0.35
	mat.subsurf_scatter_enabled = true
	mat.subsurf_scatter_strength = 0.15
	mat.uv1_scale = Vector3(2.0, 1.0, 1.0)
	return mat


func _make_eye_material() -> StandardMaterial3D:
	_eye_material = StandardMaterial3D.new()
	_eye_material.albedo_color = Color(0.02, 0.02, 0.02)
	_eye_material.emission_enabled = true
	_eye_material.emission = Color(0.82, 0.9, 1.0)
	_eye_material.emission_energy_multiplier = eye_glow
	_eye_material.roughness = 0.1
	return _eye_material
