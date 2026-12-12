class_name PMPose
extends RefCounted
## Outils de pose : tous les os sont racines ; chaque os reçoit une transformation « repos -> posé »
## (delta) exprimée en espace squelette. Pose de l'os = Transform3D(delta.basis, delta * tête_repos).


## Delta d'un os qui va de new_head à new_tail, orienté sans vrille à partir de ref (delta du parent).
## stretch : l'os peut s'allonger (cou-périscope).
static func seg_delta(spec: PMBodySpec, bone: int, new_head: Vector3, new_tail: Vector3, ref: Basis,
		stretch: bool = false) -> Transform3D:
	var rest_vec: Vector3 = spec.tails_pos[bone] - spec.heads_pos[bone]
	var d0: Vector3 = (ref * rest_vec).normalized()
	var v: Vector3 = new_tail - new_head
	var length: float = v.length()
	var b: Basis = ref
	if length > 1e-6 and d0.length_squared() > 1e-8:
		var d1: Vector3 = v / length
		b = Basis(arc(d0, d1)) * ref
		if stretch:
			b = scale_along(d1, length / maxf(rest_vec.length(), 1e-5)) * b
	return Transform3D(b, new_head - b * spec.heads_pos[bone])


## Rotation la plus courte de a vers b (vecteurs unitaires), robuste aux cas opposés.
static func arc(a: Vector3, b: Vector3) -> Quaternion:
	var d: float = a.dot(b)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var axis: Vector3 = a.cross(Vector3.RIGHT)
		if axis.length_squared() < 1e-6:
			axis = a.cross(Vector3.UP)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(a, b)


## Base qui étire d'un facteur s le long de l'axe unitaire a.
static func scale_along(a: Vector3, s: float) -> Basis:
	var k: float = s - 1.0
	return Basis(Vector3(1.0 + k * a.x * a.x, k * a.x * a.y, k * a.x * a.z),
			Vector3(k * a.y * a.x, 1.0 + k * a.y * a.y, k * a.y * a.z),
			Vector3(k * a.z * a.x, k * a.z * a.y, 1.0 + k * a.z * a.z))


## Delta d'une rotation autour d'un pivot (espace repos), composé après le delta parent.
static func pivot_delta(parent: Transform3D, pivot: Vector3, rot: Basis) -> Transform3D:
	return parent * Transform3D(rot, pivot - rot * pivot)


## Rotation bornée : limite l'angle de q à max_angle et la pondère par weight.
static func clamp_rotation(q: Quaternion, max_angle: float, weight: float) -> Quaternion:
	var angle: float = q.get_angle()
	var limit: float = minf(angle, max_angle) * clampf(weight, 0.0, 1.0)
	if angle < 1e-5:
		return Quaternion.IDENTITY
	return Quaternion(q.get_axis().normalized(), limit)


## Bruit lisse déterministe (somme de sinus), pour tremblements et dérives.
static func wobble(t: float, seed_value: float) -> float:
	return sin(t * 1.7 + seed_value) * 0.5 + sin(t * 3.1 + seed_value * 2.3) * 0.3 + sin(t * 7.3 + seed_value * 0.7) * 0.2
