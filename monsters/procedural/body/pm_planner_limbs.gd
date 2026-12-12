class_name PMPlannerLimbs
extends RefCounted
## Jambes porteuses et bras : points d'attache, appuis au repos, IK de repos, maillage, griffes.

const P := PMGeneTable.Plan
const K := PMBodySpec.Kind


static func add_all(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var legs: Array[Dictionary] = _leg_layout(pl)
	var arms: Array[Dictionary] = _arm_layout(pl)
	# Membre manquant : une jambe si elles sont nombreuses, sinon un bras (moignon sanglant).
	if p.missing_limb:
		var pool: Array[Dictionary] = legs if legs.size() >= 4 else arms
		if not pool.is_empty():
			var lost: Dictionary = pool[pl.rng.randi_range(0, pool.size() - 1)]
			pool.erase(lost)
			_stump(pl, lost)
	# Membre surnuméraire : un bras qui sort d'un endroit absurde.
	if p.extra_limb:
		var b: int = pl.spec.spine[pl.rng.randi_range(0, pl.spec.spine.size() - 1)]
		var side: float = -1.0 if pl.rng.randf() < 0.5 else 1.0
		var sp: Array[Vector3] = pl.spec.surface_point(b, pl.rng.randf_range(0.3, 0.8), side * pl.rng.randf_range(0.6, 1.6))
		arms.append({anchor = b, root = sp[0], side = side, reach = p.arm_len * 0.8, walking = false,
				home = sp[0] + sp[1] * p.arm_len * 0.5 + Vector3.DOWN * p.arm_len * 0.3, group = 0})
	for d: Dictionary in legs:
		_make_limb(pl, d, true)
	for d: Dictionary in arms:
		_make_limb(pl, d, false)


## Description des jambes porteuses : attache, appui au sol, pôle, groupe de pas.
static func _leg_layout(pl: PMBodyPlanner) -> Array[Dictionary]:
	var p: PMPhenotype = pl.p
	var out: Array[Dictionary] = []
	var reach: float = p.leg_len
	var r: float = p.girth
	var j: PackedVector3Array = pl.joints
	var knee: Vector3 = Vector3.BACK if not p.knee_inverted else Vector3.FORWARD
	match p.plan:
		P.BIPED, P.TRIPOD:
			for side: float in [-1.0, 1.0]:
				var hip: Vector3 = j[0] + Vector3(side * r * 0.65, 0.0, 0.0)
				out.append({anchor = pl.hip_bone, root = hip, side = side, reach = reach, walking = true,
						home = Vector3(side * (r * 0.65 + 0.04 * p.scale), 0.0, 0.0), pole = knee, group = 0 if side < 0.0 else 1})
			if p.plan == P.TRIPOD:
				var rear: Vector3 = j[0] + Vector3(0.0, 0.0, -r * 0.8)
				out.append({anchor = pl.hip_bone, root = rear, side = 0.0, reach = reach, walking = true,
						home = Vector3(0.0, 0.0, -reach * 0.42), pole = -knee, group = 2})
		P.QUADRUPED:
			for pair: int in 2:
				var at: Vector3 = j[0] if pair == 0 else j[j.size() - 1] - Vector3(0.0, 0.0, r * 0.4)
				var anchor: int = pl.hip_bone if pair == 0 else pl.chest_bone
				for side: float in [-1.0, 1.0]:
					var root: Vector3 = at + Vector3(side * r * 0.75, -r * 0.3, 0.0)
					var front_knee: Vector3 = knee if pair == 0 else -knee
					out.append({anchor = anchor, root = root, side = side, reach = reach, walking = true,
							home = Vector3(root.x + side * 0.03, 0.0, root.z), pole = front_knee,
							group = (pair + (0 if side < 0.0 else 1)) % 2})
		P.HEXAPOD, P.CENTIPEDE:
			var pairs: int = p.leg_pairs
			for pair: int in pairs:
				var t: float = (float(pair) + 0.5) / float(pairs)
				var seg: int = mini(int(t * float(pl.spec.spine.size())), pl.spec.spine.size() - 1)
				var bone: int = pl.spec.spine[seg]
				var at: Vector3 = j[0].lerp(j[j.size() - 1], t)
				for side: float in [-1.0, 1.0]:
					var root: Vector3 = at + Vector3(side * r * 0.8, -r * 0.2, 0.0)
					var splay: float = (t - 0.5) * reach * 0.5
					out.append({anchor = bone, root = root, side = side, reach = reach, walking = true,
							home = Vector3(side * (r * 0.8 + reach * 0.62), 0.0, root.z + splay),
							pole = Vector3(side * 0.3, 1.0, 0.0), group = (pair + (0 if side < 0.0 else 1)) % 2, foot_down = true})
		P.ARACHNID:
			var center: Vector3 = j[j.size() - 2]
			for pair: int in 4:
				var ang: float = deg_to_rad(lerpf(40.0, 140.0, float(pair) / 3.0))
				for side: float in [-1.0, 1.0]:
					var radial := Vector3(side * sin(ang), 0.0, cos(ang))
					var root: Vector3 = center + radial * r * 0.8
					var home: Vector3 = Vector3(root.x, 0.0, root.z) + radial * reach * 0.72
					out.append({anchor = pl.chest_bone if pair < 2 else pl.hip_bone, root = root, side = side,
							reach = reach, walking = true, home = home, pole = (Vector3.UP * 1.4 + radial).normalized(),
							group = (pair + (0 if side < 0.0 else 1)) % 2, foot_down = true})
	return out


static func _arm_layout(pl: PMBodyPlanner) -> Array[Dictionary]:
	var p: PMPhenotype = pl.p
	var out: Array[Dictionary] = []
	if p.arm_pairs == 0:
		return out
	var r: float = p.girth
	var top: Vector3 = pl.joints[pl.joints.size() - 1]
	for pair: int in p.arm_pairs:
		for side: float in [-1.0, 1.0]:
			var d: Dictionary = {side = side, reach = p.arm_len * pl.asym_factor(), walking = false, group = 0 if side < 0.0 else 1}
			match p.plan:
				P.CRAWLER:
					var root: Vector3 = top + Vector3(side * r * 0.9, -r * 0.25, -float(pair) * r * 1.2)
					d.anchor = pl.chest_bone
					d.root = root
					if pair == 0:
						d.walking = true
						d.home = Vector3(side * (r * 0.9 + 0.12 * p.scale), 0.0, root.z + p.arm_len * 0.42)
						d.pole = Vector3(side * 0.7, 0.3, -1.0).normalized()
					else:
						d.home = root + Vector3(side * 0.2, -p.arm_len * 0.5, p.arm_len * 0.4)
				P.FLOATER:
					var k: int = mini(pair, pl.spec.spine.size() - 1)
					var b: int = pl.spec.spine[k]
					d.anchor = b
					d.root = pl.spec.heads_pos[b] + Vector3(side * r * 0.9, 0.0, 0.0)
					d.home = d.root + Vector3(side * 0.15 * p.scale, -p.arm_len * 0.92, 0.1 * p.scale)
					d.pole = Vector3(side * 0.6, 0.0, -1.0).normalized()
				P.BIPED, P.TRIPOD:
					var k: int = maxi(0, pl.spec.spine.size() - 1 - pair)
					var b: int = pl.spec.spine[k]
					var at: Vector3 = pl.spec.tails_pos[b].lerp(pl.spec.heads_pos[b], 0.15 + 0.2 * float(pair))
					d.anchor = b
					d.root = at + Vector3(side * r * 1.15, 0.0, 0.0)
					d.home = d.root + Vector3(side * 0.12 * p.scale, -p.arm_len * 0.9, 0.12 * p.scale)
					d.pole = Vector3(side * 0.3, 0.0, -1.0).normalized()
				_:
					var b2: int = pl.chest_bone
					d.anchor = b2
					d.root = top + Vector3(side * r * 0.85, -r * 0.2, -float(pair) * r)
					d.home = d.root + Vector3(side * 0.1, -p.arm_len * 0.5, p.arm_len * 0.55)
					d.pole = Vector3(side * 0.4, -0.2, -1.0).normalized()
			d.phase = PI if side > 0.0 else 0.0
			out.append(d)
	return out


static func _make_limb(pl: PMBodyPlanner, d: Dictionary, is_leg: bool) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var limb := PMBodySpec.Limb.new()
	var reach: float = float(d.reach) * (maxf(1.0, pl.asym_factor()) if is_leg and p.asym > 0.5 else 1.0)
	var foot_down: bool = bool(d.get("foot_down", false))
	var end_len: float = reach * (0.16 if foot_down else (0.22 if is_leg else 0.2))
	var upper: float = reach * 0.5
	var lower: float = reach * 0.5
	limb.anchor = int(d.anchor)
	limb.side = float(d.side)
	limb.walking = bool(d.walking)
	limb.group = int(d.get("group", 0))
	limb.phase = float(d.get("phase", 0.0))
	limb.foot_down = foot_down
	limb.pole = d.get("pole", Vector3(0.0, 0.0, -1.0))
	limb.thick = p.leg_thick * (1.0 if is_leg else 0.8)
	if not is_leg and not p.has_legs():
		limb.thick = maxf(limb.thick, p.girth * 0.32)
	var root: Vector3 = d.root
	var home: Vector3 = d.home
	# Point visé par le poignet / la cheville au repos.
	var wrist: Vector3
	var toe: Vector3
	if limb.walking:
		if foot_down:
			wrist = home + Vector3.UP * end_len
			toe = home
		else:
			var fwd := Vector3(0.0, 0.0, 1.0)
			wrist = home + Vector3.UP * end_len * 0.35 - fwd * end_len * 0.3
			toe = wrist + (fwd * 0.93 + Vector3.DOWN * 0.35).normalized() * end_len
			toe.y = maxf(toe.y, 0.0)
	else:
		wrist = home
		if wrist.y < 0.06:
			wrist.y = 0.06
		var hand_dir: Vector3 = (wrist - root).normalized()
		toe = wrist + hand_dir * end_len
		if toe.y < 0.02:
			toe.y = 0.02
	# Portée insuffisante : appui rapproché à l'horizontale (pied toujours au sol), sinon cible
	# rapprochée en ligne droite (bras).
	var max_d: float = (upper + lower) * 0.985
	if root.distance_to(wrist) > max_d:
		var old: Vector3 = wrist
		if limb.walking:
			var dh: float = root.y - wrist.y
			var flat := Vector2(wrist.x - root.x, wrist.z - root.z)
			var max_flat: float = sqrt(maxf(max_d * max_d - dh * dh, 0.0))
			flat = flat.limit_length(max_flat)
			wrist = Vector3(root.x + flat.x, wrist.y, root.z + flat.y)
		else:
			wrist = root + (wrist - root) * (max_d / root.distance_to(wrist))
		toe += wrist - old
		if limb.walking:
			home = Vector3(toe.x, 0.0, toe.z)
	limb.home = home if limb.walking else wrist
	var elbow: Vector3 = MonsterIK.two_bone_ik(root, wrist, upper, lower, limb.pole)
	# Coude / genou sous le sol : on le replie vers le haut.
	if elbow.y < limb.thick * 1.2:
		limb.pole = (Vector3.UP + limb.pole * 0.3).normalized()
		elbow = MonsterIK.two_bone_ik(root, wrist, upper, lower, limb.pole)
	var kind: int = K.LEG if is_leg or limb.walking else K.ARM
	var b0: int = spec.add_bone("upper", kind, root, elbow, limb.anchor, limb.thick, limb.thick * 0.7)
	var b1: int = spec.add_bone("lower", kind, elbow, wrist, b0, limb.thick * 0.7, limb.thick * 0.45)
	var b2: int = spec.add_bone("end", kind, wrist, toe, b1, limb.thick * 0.45, limb.thick * 0.3)
	limb.bones = PackedInt32Array([b0, b1, b2])
	limb.lengths = PackedFloat32Array([upper, lower, end_len])
	spec.limbs.append(limb)
	_limb_mesh(pl, limb, root, elbow, wrist, toe)


static func _limb_mesh(pl: PMBodyPlanner, limb: PMBodySpec.Limb, root: Vector3, elbow: Vector3, wrist: Vector3, toe: Vector3) -> void:
	var p: PMPhenotype = pl.p
	var t: float = limb.thick
	var tube: PMBodySpec.Prim = pl.spec.add_tube(PackedVector3Array([root, elbow, wrist, toe]),
			PackedFloat32Array([t, t * 0.72, t * 0.48, t * 0.32]), limb.bones,
			pl.skin, pl.dark.lerp(pl.skin, 0.25), 9, 4)
	tube.cap_start = false
	# Attache (clavicule / hanche) : relie le membre à l'axe du tronc, sans trou.
	var a: Vector3 = pl.spec.heads_pos[limb.anchor]
	var b: Vector3 = pl.spec.tails_pos[limb.anchor]
	var ab: Vector3 = b - a
	var u: float = clampf((root - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var inner: Vector3 = a + ab * u
	if inner.distance_to(root) > t * 0.5:
		var link: PMBodySpec.Prim = pl.spec.add_tube(PackedVector3Array([inner, root]), PackedFloat32Array([t * 1.4, t * 1.1]),
				PackedInt32Array([limb.anchor]), pl.skin, pl.skin, 9, 2)
		link.cap_start = false
	# Articulation noueuse.
	pl.spec.add_ellipsoid(limb.bones[1], elbow, Basis.from_scale(Vector3.ONE * t * 0.85), pl.skin.lerp(pl.dark, 0.2), 0, limb.bones[0])
	pl.spec.add_ellipsoid(limb.bones[0], root, Basis.from_scale(Vector3.ONE * t * 1.15), pl.skin, 0, limb.anchor)
	# Griffes / doigts au bout.
	var dir: Vector3 = (toe - wrist).normalized()
	var side_axis: Vector3 = dir.cross(Vector3.UP)
	if side_axis.length_squared() < 1e-4:
		side_axis = Vector3.RIGHT
	side_axis = side_axis.normalized()
	var count: int = 3 if not limb.foot_down else 1
	var claw_len: float = (0.03 + p.claws * 0.14) * p.scale * (0.6 if limb.foot_down else 1.0)
	for f: int in count:
		var off: float = (float(f) - float(count - 1) * 0.5) * t * 0.55
		var base: Vector3 = toe + side_axis * off
		var tip: Vector3 = base + (dir + side_axis * off * 2.0).normalized() * claw_len
		tip.y = maxf(tip.y, 0.0)
		pl.spec.add_spike(limb.bones[2], base, tip, t * 0.22, pl.claw, Vector3.DOWN * claw_len * 0.25)


## Moignon : court tube terminé par une plaie.
static func _stump(pl: PMBodyPlanner, d: Dictionary) -> void:
	var root: Vector3 = d.root
	var home: Vector3 = d.home
	var dir: Vector3 = (home - root).normalized()
	var length: float = float(d.reach) * 0.22
	var t: float = pl.p.leg_thick
	var end: Vector3 = root + dir * length
	pl.spec.add_tube(PackedVector3Array([root, end]), PackedFloat32Array([t * 1.1, t * 0.95]),
			PackedInt32Array([int(d.anchor)]), pl.skin, pl.skin.lerp(pl.dark, 0.3), 9, 2)
	pl.spec.add_ellipsoid(int(d.anchor), end, Basis.from_scale(Vector3.ONE * t * 0.9), Color(0.45, 0.05, 0.05))
