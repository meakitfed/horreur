extends RefCounted
## Squelette d'un modèle vu par l'outil de cuisson : poses globales, pose de liaison (seule référence
## fiable, voir FootRig), IK des jambes et écriture d'une Animation à partir de poses globales.

const FootRigC := preload("res://player/character/locomotion/foot_rig.gd")
## Os jamais écrits : racine et cibles de genou du rig d'origine (sans effet sur le maillage).
const SKIP: Array[String] = ["Root", "PT.L", "PT.R"]
## Os dont la position est animée (les autres gardent leur longueur d'os).
const MOVING: Array[String] = ["Body", "Foot.L", "Foot.R"]
## Extension maximale d'une jambe (part de sa longueur) : le genou ne claque jamais en butée.
const REACH := 0.995

var sk: Skeleton3D
var feet: FootRig
var order: Array[int] = []
var bind: Array[Transform3D] = []
var bind_locals: Array[Transform3D] = []
var rest_locals: Array[Transform3D] = []
var prefix: String = ""


func _init(p_sk: Skeleton3D, p_prefix: String = "") -> void:
	sk = p_sk
	prefix = p_prefix
	order = FootRigC.parents_first(sk)
	for b: int in sk.get_bone_count():
		rest_locals.append(sk.get_bone_rest(b))


## Géométrie des jambes et pose de liaison (modèles Quaternius seulement).
func with_bind() -> RefCounted:
	feet = FootRigC.create(sk)
	bind = FootRigC.bind_globals(sk)
	bind_locals = to_locals(bind)
	return self


func bone(bone_name: String) -> int:
	return sk.find_bone(bone_name)


func to_globals(locals: Array[Transform3D]) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	g.resize(locals.size())
	for b: int in order:
		var p: int = sk.get_bone_parent(b)
		g[b] = locals[b] if p < 0 else g[p] * locals[b]
	return g


func to_locals(g: Array[Transform3D]) -> Array[Transform3D]:
	var l: Array[Transform3D] = []
	l.resize(g.size())
	for b: int in order:
		var p: int = sk.get_bone_parent(b)
		l[b] = g[b] if p < 0 else g[p].affine_inverse() * g[b]
	return l


## Poses locales de l'animation au temps t (os sans piste : repos).
func sample(anim: Animation, t: float) -> Array[Transform3D]:
	var locals: Array[Transform3D] = rest_locals.duplicate()
	for i: int in anim.get_track_count():
		var b: int = sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
		if b < 0:
			continue
		var tr: Transform3D = locals[b]
		match anim.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				tr.origin = anim.position_track_interpolate(i, t)
			Animation.TYPE_ROTATION_3D:
				tr.basis = Basis(anim.rotation_track_interpolate(i, t))
		locals[b] = tr
	return locals


## De combien baisser le bassin pour que les deux pieds soient atteignables.
func missing_drop(g: Array[Transform3D], targets: Array[Transform3D]) -> float:
	var drop: float = 0.0
	for s: int in 2:
		var hip: Vector3 = g[feet.thigh[s]].origin
		var to: Vector3 = hip - targets[s].origin
		var l: float = feet.leg_len(s) * REACH
		var flat: float = minf(Vector2(to.x, to.z).length(), l * 0.98)
		drop = maxf(drop, to.y - sqrt(l * l - flat * flat))
	return drop


## Pose les pieds sur targets et plie les jambes en conséquence (g modifié sur place).
func place_feet(g: Array[Transform3D], targets: Array[Transform3D]) -> void:
	for s: int in 2:
		var t: int = feet.thigh[s]
		var n: int = feet.shin[s]
		var hip: Vector3 = g[t].origin
		var old_knee: Vector3 = g[n].origin
		var old_tip: Vector3 = g[n] * Vector3(0.0, feet.shin_len[s], 0.0)
		var knee: Vector3 = feet.solve_knee(s, hip, targets[s].origin, old_knee)
		g[t].basis = FootRigC.swing(g[t].basis, old_knee - hip, knee - hip)
		g[n] = Transform3D(FootRigC.swing(g[n].basis, old_tip - old_knee, targets[s].origin - knee), knee)
		g[feet.foot[s]] = targets[s]


## Décale tout le haut du corps et les cuisses (tout ce qui pend du bassin) de offset.
func shift_body(g: Array[Transform3D], offset: Vector3) -> void:
	for b: int in order:
		if b != feet.foot[0] and b != feet.foot[1] and sk.get_bone_parent(b) >= 0:
			g[b].origin += offset


## Animation à partir de poses globales également espacées (la dernière clé ferme la boucle).
func write(frames: Array, length: float, loop: bool) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var poses: Array = frames.map(func(g: Array[Transform3D]) -> Array[Transform3D]: return to_locals(g))
	var last: int = poses.size() - 1
	for b: int in order:
		var bone_name: String = sk.get_bone_name(b)
		if SKIP.has(bone_name):
			continue
		var path := NodePath("%s:%s" % [prefix, bone_name])
		var rot: Array[Quaternion] = []
		for f: int in poses.size():
			var q: Quaternion = (poses[f][b] as Transform3D).basis.orthonormalized().get_rotation_quaternion()
			rot.append(q if rot.is_empty() or rot[f - 1].dot(q) >= 0.0 else -q)
		var t: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, path)
		# Os immobile (doigts, colonne au repos) : une seule clé.
		var still: bool = rot.all(func(q: Quaternion) -> bool: return rot[0].angle_to(q) < 0.0005)
		for f: int in (1 if still else poses.size()):
			anim.rotation_track_insert_key(t, length * f / maxi(last, 1), rot[f])
		if MOVING.has(bone_name):
			var tp: int = anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(tp, path)
			for f: int in poses.size():
				anim.position_track_insert_key(tp, length * f / maxi(last, 1), (poses[f][b] as Transform3D).origin)
	return anim
