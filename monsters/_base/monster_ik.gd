@tool
class_name MonsterIK
extends RefCounted
## Outils géométriques communs pour animer un monstre procédural (colonne en courbe, membres en IK).


## Point d'une courbe de Bézier quadratique (a -> b, point de contrôle c), s dans 0..1.
static func bezier(a: Vector3, c: Vector3, b: Vector3, s: float) -> Vector3:
	var u: float = 1.0 - s
	return a * u * u + c * 2.0 * u * s + b * s * s


## IK à deux os : position du coude / genou pour que root -> coude -> extrémité atteigne target
## (longueurs l1, l2), plié du côté de pole.
static func two_bone_ik(root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var to: Vector3 = target - root
	var dist: float = to.length()
	var n: Vector3 = to / dist if dist > 1e-5 else Vector3.DOWN
	var d: float = clampf(dist, absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var bend: Vector3 = pole - n * pole.dot(n)
	if bend.length_squared() < 1e-6:
		bend = Vector3.UP - n * n.y
		if bend.length_squared() < 1e-6:
			bend = Vector3.BACK
	bend = bend.normalized()
	var cos_a: float = clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var a: float = acos(cos_a)
	return root + n * cos(a) * l1 + bend * sin(a) * l1
