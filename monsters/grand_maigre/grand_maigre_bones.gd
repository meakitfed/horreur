@tool
class_name GrandMaigreBones
extends RefCounted
## Écrit dans le squelette les poses globales calculées par GrandMaigreRig (repère du squelette, parents d'abord).


## Un os raccourci contre un mur cisaille le repère de ses enfants : on n'en garde que rotation et échelle,
## et chaque enfant repart de la pose réellement obtenue (sa position reste exacte).
static func write(skeleton: Skeleton3D, poses: Array[Transform3D], parents: PackedInt32Array) -> void:
	for i: int in poses.size():
		var above: Transform3D = Transform3D.IDENTITY if parents[i] < 0 else poses[parents[i]]
		var local: Transform3D = above.affine_inverse() * poses[i]
		var turn: Quaternion = local.basis.orthonormalized().get_rotation_quaternion().normalized()
		var size: Vector3 = local.basis.get_scale().abs()
		skeleton.set_bone_pose_position(i, local.origin)
		skeleton.set_bone_pose_rotation(i, turn)
		skeleton.set_bone_pose_scale(i, size)
		poses[i] = above * Transform3D(Basis(turn).scaled_local(size), local.origin)
