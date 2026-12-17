class_name FootRig
extends RefCounted
## Géométrie des jambes d'un modèle Quaternius, lue dans sa pose de liaison (Skin, T-pose) : le
## « repos » du squelette de ces modèles est une pose quelconque (pied gauche tourné de 58°) et ne
## sert donc jamais de référence. Les pieds (Foot.L/R) sont enfants de Root : rien ne les relie au
## tibia, c'est l'IK (solve_knee) qui recolle la jambe au pied.
## Un pied se décrit par une ancre (point au sol du pied posé à plat), un lacet, une inclinaison
## (déroulé talon / plante) et une levée : decompose() et compose() passent de l'un à l'autre. Le
## pied pivote sur son point le plus bas (talon ou plante) : le point d'appui reste immobile
## pendant le déroulé.
## Repère du squelette : +Z vers l'avant, +X vers la gauche. Côté 0 : gauche, 1 : droite.

const SIDES: Array[String] = ["L", "R"]
## Talon et plante, en part de la longueur de la semelle.
const HEEL_AT := 0.08
const BALL_AT := 0.72


## Pied décomposé (voir l'en-tête).
class Foot:
	var anchor: Vector3 = Vector3.ZERO ## point au sol (y = 0 dans le repère du squelette)
	var yaw: float = 0.0
	var tilt: Basis = Basis.IDENTITY
	var lift: float = 0.0


var body: int = -1
var thigh: Array[int] = [-1, -1]
var shin: Array[int] = [-1, -1]
var foot: Array[int] = [-1, -1]
var thigh_len: Array[float] = [0.0, 0.0]
var shin_len: Array[float] = [0.0, 0.0]
## Base globale du pied à plat, pointe vers l'avant, et son inverse.
var flat: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var heel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var ball: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _flat_inv: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]


static func create(sk: Skeleton3D) -> FootRig:
	var r := FootRig.new()
	var bind: Array[Transform3D] = bind_globals(sk)
	r.body = sk.find_bone("Body")
	for s: int in 2:
		r.thigh[s] = sk.find_bone("UpperLeg." + SIDES[s])
		r.shin[s] = sk.find_bone("LowerLeg." + SIDES[s])
		r.foot[s] = sk.find_bone("Foot." + SIDES[s])
		var f: Transform3D = bind[r.foot[s]]
		r.thigh_len[s] = bind[r.thigh[s]].origin.distance_to(bind[r.shin[s]].origin)
		r.shin_len[s] = bind[r.shin[s]].origin.distance_to(f.origin)
		r.flat[s] = f.basis.orthonormalized()
		r._flat_inv[s] = r.flat[s].inverse()
		var sole: AABB = _foot_box(sk, r.foot[s])
		var x: float = sole.get_center().x - f.origin.x
		r.heel[s] = Vector3(x, sole.position.y - f.origin.y, sole.position.z + sole.size.z * HEEL_AT - f.origin.z)
		r.ball[s] = Vector3(x, sole.position.y - f.origin.y, sole.position.z + sole.size.z * BALL_AT - f.origin.z)
	return r


## Poses globales de liaison de tous les os (pièces du modèle) ; un os sans liaison suit son parent.
static func bind_globals(sk: Skeleton3D) -> Array[Transform3D]:
	var known: Dictionary[int, Transform3D] = {}
	for n: Node in sk.get_children():
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.skin == null:
			continue
		for i: int in mi.skin.get_bind_count():
			var b: int = bind_bone(sk, mi.skin, i)
			if b >= 0 and not known.has(b):
				known[b] = mi.skin.get_bind_pose(i).affine_inverse()
	var out: Array[Transform3D] = []
	out.resize(sk.get_bone_count())
	for b: int in parents_first(sk):
		var p: int = sk.get_bone_parent(b)
		if known.has(b):
			out[b] = known[b]
		else:
			out[b] = sk.get_bone_rest(b) if p < 0 else out[p] * sk.get_bone_rest(b)
	return out


static func bind_bone(sk: Skeleton3D, skin: Skin, i: int) -> int:
	var b: int = skin.get_bind_bone(i)
	return b if b >= 0 else sk.find_bone(skin.get_bind_name(i))


## Os du squelette, parents d'abord.
static func parents_first(sk: Skeleton3D) -> Array[int]:
	var out: Array[int] = []
	for b: int in sk.get_bone_count():
		if sk.get_bone_parent(b) < 0:
			out.append(b)
	var i: int = 0
	while i < out.size():
		for c: int in sk.get_bone_children(out[i]):
			out.append(c)
		i += 1
	return out


## Boîte (pose de liaison) des sommets portés surtout par l'os du pied.
static func _foot_box(sk: Skeleton3D, bone: int) -> AABB:
	var box := AABB()
	var first: bool = true
	for n: Node in sk.get_children():
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null or mi.skin == null or not String(mi.name).contains("Feet"):
			continue
		for surf: int in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(surf)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per: int = floori(float(bones.size()) / maxi(v.size(), 1))
			for i: int in v.size():
				for j: int in per:
					if w[i * per + j] > 0.5 and bind_bone(sk, mi.skin, bones[i * per + j]) == bone:
						if first:
							box = AABB(v[i], Vector3.ZERO)
							first = false
						else:
							box = box.expand(v[i])
	return box


func leg_len(s: int) -> float:
	return thigh_len[s] + shin_len[s]


## Décompose la pose globale (repère du squelette) du pied s dans out.
func decompose(s: int, g: Transform3D, out: Foot) -> void:
	var rel: Basis = g.basis.orthonormalized() * _flat_inv[s]
	var q: Quaternion = rel.get_rotation_quaternion()
	out.yaw = wrapf(2.0 * atan2(q.y, q.w), -PI, PI)
	var turn := Basis(Vector3.UP, out.yaw)
	out.tilt = turn.inverse() * rel
	var pivot: Vector3 = _pivot(s, rel)
	var low: Vector3 = g.origin + rel * pivot
	out.lift = low.y
	out.anchor = low - turn * pivot
	out.anchor.y = 0.0


## Pose globale du pied s au-dessus de ground (point au sol), normale du sol up.
func compose(s: int, ground: Vector3, yaw: float, tilt: Basis, lift: float, up: Vector3 = Vector3.UP) -> Transform3D:
	var turn := Basis(Vector3.UP, yaw)
	var rel: Basis = turn * tilt
	var pivot: Vector3 = _pivot(s, rel)
	var low: Vector3 = rel * pivot
	var at: Vector3 = turn * pivot - low
	at.y = lift - low.y
	if not up.is_equal_approx(Vector3.UP):
		var lean := Basis(Quaternion(Vector3.UP, up))
		at = lean * at
		rel = lean * rel
	return Transform3D(rel * flat[s], ground + at)


## Point d'appui (le plus bas du talon et de la plante) pour l'orientation rel.
func _pivot(s: int, rel: Basis) -> Vector3:
	return heel[s] if (rel * heel[s]).y <= (rel * ball[s]).y else ball[s]


## Genou d'une jambe hanche -> cheville, du côté indiqué par hint (position du genou animé) ; ahead
## (avant du pied) départage une jambe presque tendue, dont le genou animé ne dit plus rien.
func solve_knee(s: int, hip: Vector3, ankle: Vector3, hint: Vector3, ahead: Vector3 = Vector3.BACK) -> Vector3:
	var a: float = thigh_len[s]
	var b: float = shin_len[s]
	var to: Vector3 = ankle - hip
	var d: float = clampf(to.length(), absf(a - b) + 0.001, a + b - 0.0005)
	var axis: Vector3 = to.normalized()
	var along: float = (a * a - b * b + d * d) / (2.0 * d)
	# Le genou part vers l'avant du pied ; le genou animé ne fait que l'ouvrir ou le fermer un peu.
	var out: Vector3 = ahead - axis * ahead.dot(axis)
	var anim: Vector3 = hint - hip
	anim -= axis * anim.dot(axis)
	if out.length_squared() > 1e-8 and anim.length_squared() > 1e-8:
		out = out.normalized()
		out += anim.normalized() * clampf(anim.normalized().dot(out), 0.0, 1.0) * 0.5
	if out.length_squared() < 1e-8:
		out = Vector3.BACK - axis * axis.z
	return hip + axis * along + out.normalized() * sqrt(maxf(a * a - along * along, 0.0))


## Tourne au plus court la base d'un os dont la direction passe de from à to.
static func swing(basis: Basis, from: Vector3, to: Vector3) -> Basis:
	if from.length_squared() < 1e-10 or to.length_squared() < 1e-10:
		return basis
	return Basis(Quaternion(from.normalized(), to.normalized())) * basis
