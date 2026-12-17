class_name LookModifier
extends SkeletonModifier3D
## Applique le regard (LookMotor) au squelette par-dessus l'animation : chaque os, du bassin à la
## tête, reçoit l'angle cumulé ; puis la tête et le cou effacent une partie du balancement du clip
## pour rester sur le regard. Repère du squelette : avant = +Z (modèles Quaternius).
## Ordre : après les pieds (locomotion/), avant les bras et les mains.

var motor: LookMotor
## Hochement de la parole (radians).
var nod: float = 0.0
## Résultat de la dernière pose, dans le repère du squelette.
var face := Basis.IDENTITY
var head_origin := Vector3.ZERO

## Orientation de la tête quand le visage regarde droit devant (pose d'attache du maillage : la pose de
## repos de certains modèles est légèrement tournée).
var _rest := Basis.IDENTITY
var _bones: Array[int] = []


func _ready() -> void:
	_resolve()


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_resolve()


## Se place après les modificateurs de locomotion et avant tous les autres.
func place_in_order() -> void:
	var sk: Node = get_parent()
	if sk == null:
		return
	var first: int = -1
	var last_loco: int = -1
	for n: Node in sk.get_children():
		if n == self or not n is SkeletonModifier3D:
			continue
		var script: Script = n.get_script() as Script
		if script != null and script.resource_path.contains("/locomotion/"):
			last_loco = n.get_index()
		elif first < 0:
			first = n.get_index()
	var mine: int = get_index()
	if last_loco > mine:
		sk.move_child(self, last_loco)
	elif first >= 0 and mine > first and first > last_loco:
		sk.move_child(self, first)


func _resolve() -> void:
	_bones.clear()
	var sk: Skeleton3D = get_skeleton()
	if sk == null or motor == null:
		return
	for b: LookBone in motor.profile.bones:
		var i: int = sk.find_bone(b.bone)
		if i < 0:
			push_warning("Regard : os « %s » absent du squelette" % b.bone)
			_bones.clear()
			return
		_bones.append(i)
	if not _bones.is_empty():
		_rest = bind_pose(sk, motor.profile.bones[-1].bone).basis.orthonormalized()


## Place de l'os dans le repère du modèle non déformé (attache du maillage, repos à défaut).
static func bind_pose(sk: Skeleton3D, bone: String) -> Transform3D:
	var index: int = sk.find_bone(bone)
	for n: Node in sk.get_children():
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.skin == null:
			continue
		for i: int in mi.skin.get_bind_count():
			if mi.skin.get_bind_name(i) == bone or (mi.skin.get_bind_name(i).is_empty() and mi.skin.get_bind_bone(i) == index):
				return mi.skin.get_bind_pose(i).affine_inverse()
	return sk.get_bone_global_rest(index)


## Rotation de l'avant (+Z) vers le lacet et le tangage donnés.
static func aim(p_yaw: float, p_pitch: float) -> Basis:
	return Basis(Vector3.UP, p_yaw) * Basis(Vector3.RIGHT, -p_pitch)


func _process_modification_with_delta(_delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or motor == null or _bones.is_empty():
		return
	var anim: Array[Basis] = []
	for b: int in _bones:
		anim.append(sk.get_bone_global_pose(b).basis)
	var y: float = 0.0
	var p: float = 0.0
	for i: int in _bones.size():
		y += motor.yaw[i].x
		p += motor.pitch[i].x
		_set_basis(sk, _bones[i], aim(y, p) * anim[i])
	_stabilize(sk, aim(y, p) * _rest)
	var head: Transform3D = sk.get_bone_global_pose(_bones[-1])
	face = head.basis.orthonormalized() * _rest.inverse()
	head_origin = head.origin


## Ramène la tête vers want ; le cou fait la moitié du chemin.
func _stabilize(sk: Skeleton3D, want: Basis) -> void:
	var head: int = _bones[-1]
	var now: Basis = sk.get_bone_global_pose(head).basis
	var fix: Quaternion = (want * now.orthonormalized().inverse()).get_rotation_quaternion()
	var angle: float = absf(wrapf(fix.get_angle(), -PI, PI))
	var part: float = motor.profile.stabilize
	if angle > 0.0001:
		part *= minf(1.0, deg_to_rad(motor.profile.stabilize_max) / angle)
	var turn: Quaternion = Quaternion.IDENTITY.slerp(fix, part)
	if _bones.size() > 1:
		var neck: int = _bones[-2]
		_set_basis(sk, neck, Basis(Quaternion.IDENTITY.slerp(turn, 0.5)) * sk.get_bone_global_pose(neck).basis)
	var side: Vector3 = (want * _rest.inverse() * Vector3.RIGHT).normalized()
	_set_basis(sk, head, Basis(side, nod) * Basis(turn) * now)


static func _set_basis(sk: Skeleton3D, bone: int, b: Basis) -> void:
	sk.set_bone_global_pose(bone, Transform3D(b, sk.get_bone_global_pose(bone).origin))
