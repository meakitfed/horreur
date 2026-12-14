class_name PMPoseLimbs
extends RefCounted
## Pose des membres : jambes porteuses (appuis du PMGait + IK deux os), bras (balancier, attaque,
## se gratter, compter ses doigts, se cacher le visage). La cible hors de portée est raccourcie
## AVANT l'IK (le bout du pied reste sur la droite hanche -> appui) ; le bassin est abaissé par
## l'animateur (pelvis_drop) quand une jambe dépasse leg_reach_limit de sa portée.


static func apply(an: PMAnimator, inv: Transform3D) -> void:
	var spec: PMBodySpec = an.spec
	var walk_index: int = 0
	for li: int in spec.limbs.size():
		var limb: PMBodySpec.Limb = spec.limbs[li]
		if limb.walking:
			_leg(an, limb, walk_index, inv)
			walk_index += 1
		else:
			_arm(an, limb, li)


## Jambes seules (pantin en stop motion : entre deux poses, les pieds restent plantés).
static func apply_legs(an: PMAnimator, inv: Transform3D) -> void:
	var walk_index: int = 0
	for limb: PMBodySpec.Limb in an.spec.limbs:
		if limb.walking:
			_leg(an, limb, walk_index, inv)
			walk_index += 1


## Cibles de la jambe k : [hanche, cheville voulue, bout du pied voulu] (espace squelette).
static func _targets(an: PMAnimator, limb: PMBodySpec.Limb, k: int, inv: Transform3D) -> PackedVector3Array:
	var spec: PMBodySpec = an.spec
	var g: PMGait = an.gait
	var anchor: Transform3D = an.deltas[limb.anchor]
	var b0: int = limb.bones[0]
	var b2: int = limb.bones[2]
	var hip: Vector3 = anchor * spec.heads_pos[b0]
	var contact: Vector3 = g.home_of(k) if k < g.homes.size() else limb.home
	var foot: Vector3 = contact
	var lift: float = 0.0
	var tilt := Basis.IDENTITY
	if g.initialized:
		foot = g.support_local(k, inv)
		lift = g.lift[k]
		var n: Vector3 = g.normal_local(k, inv)
		tilt = Basis(PMPose.clamp_rotation(PMPose.arc(Vector3.UP, n), g.tuning.foot_tilt_max, 1.0))
	# Le bout du pied (contact au repos) se pose sur l'appui ; cheville et orteil gardent leur
	# décalage de repos, inclinés selon la normale du sol ; levés pendant le pas.
	var ankle: Vector3 = foot + tilt * (spec.heads_pos[b2] - contact) + Vector3.UP * lift
	var toe: Vector3 = foot + tilt * (spec.tails_pos[b2] - contact) + Vector3.UP * lift * 0.7
	return PackedVector3Array([hip, ankle, toe])


## Abaissement du bassin (m, >= 0) qui ramène la jambe la plus tendue à leg_reach_limit de sa
## portée, borné à max_drop_hip × hauteur de hanche. Lit les deltas de colonne déjà posés.
static func pelvis_drop(an: PMAnimator, inv: Transform3D) -> float:
	if not an.gait.initialized:
		return 0.0
	var tu: PMGaitTuning = an.gait.tuning
	var drop: float = 0.0
	var walk_index: int = 0
	for limb: PMBodySpec.Limb in an.spec.limbs:
		if not limb.walking:
			continue
		var tg: PackedVector3Array = _targets(an, limb, walk_index, inv)
		walk_index += 1
		var limit: float = (limb.lengths[0] + limb.lengths[1]) * tu.leg_reach_limit
		var v: Vector3 = tg[0] - tg[1]
		if v.length() <= limit:
			continue
		var flat: float = Vector2(v.x, v.z).length()
		var need: float = v.y  # au pire : hanche descendue au niveau de la cheville
		if flat < limit:
			need = v.y - sqrt(limit * limit - flat * flat)
		drop = maxf(drop, need)
	return clampf(drop, 0.0, an.spec.hip_height * tu.max_drop_hip)


static func _leg(an: PMAnimator, limb: PMBodySpec.Limb, k: int, inv: Transform3D) -> void:
	var spec: PMBodySpec = an.spec
	var anchor: Transform3D = an.deltas[limb.anchor]
	var b0: int = limb.bones[0]
	var b1: int = limb.bones[1]
	var b2: int = limb.bones[2]
	var tg: PackedVector3Array = _targets(an, limb, k, inv)
	var hip: Vector3 = tg[0]
	var wanted: Vector3 = tg[1]
	var ankle: Vector3 = wanted
	var toe: Vector3 = tg[2]
	# Hors de portée : raccourcir la cible AVANT l'IK (le pied suit la cheville).
	var reach: float = limb.lengths[0] + limb.lengths[1]
	var dist: float = hip.distance_to(ankle)
	if dist > reach * 0.999:
		ankle = hip + (ankle - hip) * (reach * 0.999 / dist)
		toe += ankle - wanted
	var pole: Vector3 = anchor.basis * limb.pole
	var knee: Vector3 = MonsterIK.two_bone_ik(hip, ankle, limb.lengths[0], limb.lengths[1], pole)
	var d0: Transform3D = PMPose.seg_delta(spec, b0, hip, knee, anchor.basis)
	var d1: Transform3D = PMPose.seg_delta(spec, b1, knee, ankle, d0.basis)
	# Cheville réellement atteinte (longueurs d'os fixes) : le pied part de là.
	var reached: Vector3 = d1 * spec.tails_pos[b1]
	var toe_dir: Vector3 = toe - reached
	if toe_dir.length_squared() < 1e-10:
		toe_dir = d1.basis * (spec.tails_pos[b2] - spec.heads_pos[b2])
	var d2: Transform3D = PMPose.seg_delta(spec, b2, reached, reached + toe_dir.normalized() * limb.lengths[2], d1.basis)
	an.deltas[b0] = d0
	an.deltas[b1] = d1
	an.deltas[b2] = d2
	if k < an.leg_error.size():
		an.leg_error[k] = wanted.distance_to(reached)
		an.leg_stretch[k] = hip.distance_to(reached) / maxf(reach, 1e-5)


static func _arm(an: PMAnimator, limb: PMBodySpec.Limb, li: int) -> void:
	var spec: PMBodySpec = an.spec
	var act: PMActions = an.actions
	var tu: PMGaitTuning = an.gait.tuning
	var anchor: Transform3D = an.deltas[limb.anchor]
	var b0: int = limb.bones[0]
	var b1: int = limb.bones[1]
	var b2: int = limb.bones[2]
	var shoulder: Vector3 = anchor * spec.heads_pos[b0]
	var reach: float = limb.lengths[0] + limb.lengths[1]
	var hand: Vector3 = anchor * spec.heads_pos[b2]
	# Balancier calé sur le cycle de pas (une oscillation par cycle) + couche de vie à l'arrêt.
	var swing: float = sin(an.walk_phase + limb.phase) * clampf(an.speed / 1.5, 0.0, 1.0) * reach * 0.25
	hand += anchor.basis * Vector3(0.0, 0.0, swing)
	hand += Vector3(an.life.x * limb.side, an.life.z, 0.0) * reach * tu.life_arm
	if an.p.plan == PMGeneTable.Plan.FLOATER:
		hand += Vector3(sin(an.time * 0.9 + float(li)), 0.0, cos(an.time * 0.7 + float(li))) * reach * 0.12
	var head_pos: Vector3 = an.head_point()
	# Attaque : les bras se tendent vers la cible (ou devant).
	if act.reach > 0.0:
		var target: Vector3 = an.look_local if an.look_weight > 0.0 else shoulder + anchor.basis * Vector3(0.0, 0.0, reach)
		var to_target: Vector3 = (target - shoulder).limit_length(reach * 0.98)
		hand = hand.lerp(shoulder + to_target + Vector3(limb.side * 0.1, 0.1, 0.0), act.reach)
	# Se gratter : la première main vers la tête, frottement rapide.
	if act.scratch > 0.0 and li == an.first_arm:
		var rub := Vector3(sin(an.time * 18.0), cos(an.time * 15.0), 0.0) * 0.03 * an.p.scale
		hand = hand.lerp(head_pos + Vector3(limb.side * 0.08, 0.05, 0.0) + rub, act.scratch)
	# Compter ses doigts / se cacher le visage : mains devant la tête.
	if act.count > 0.0:
		var face: Vector3 = head_pos + an.deltas[an.spec.spine[0]].basis * Vector3(limb.side * 0.07, -0.05, 0.25 * an.p.scale)
		hand = hand.lerp(face, act.count)
	# Sol : la main (doigts, griffes) ne descend pas plus bas qu'au repos sous le poignet.
	var floor_y: float = maxf(0.04, an.bone_below[b2] + 0.01) if an.bone_below.size() > b2 else 0.04
	hand.y = maxf(hand.y, floor_y)
	# Hors de portée : cible raccourcie avant l'IK.
	var dist: float = shoulder.distance_to(hand)
	if dist > reach * 0.999:
		hand = shoulder + (hand - shoulder) * (reach * 0.999 / dist)
	var pole: Vector3 = anchor.basis * limb.pole
	var elbow: Vector3 = MonsterIK.two_bone_ik(shoulder, hand, limb.lengths[0], limb.lengths[1], pole)
	var d0: Transform3D = PMPose.seg_delta(spec, b0, shoulder, elbow, anchor.basis)
	var d1: Transform3D = PMPose.seg_delta(spec, b1, elbow, hand, d0.basis)
	var wrist: Vector3 = d1 * spec.tails_pos[b1]
	# Main dans le prolongement de l'avant-bras, qui pend un peu (respire avec le corps).
	var rest_hand: Vector3 = (d1.basis * (spec.tails_pos[b2] - spec.heads_pos[b2])).normalized()
	var droop: Vector3 = Vector3.DOWN * (0.3 + 0.05 * an.life_breath)
	# Près du sol, la main reprend son orientation de repos (posée à plat) : de longs doigts
	# rigides ne basculent pas à travers le sol quand l'avant-bras pivote.
	var near: float = clampf(1.0 - (wrist.y - floor_y) / maxf(reach * 0.25, 0.05), 0.0, 1.0)
	var rest_seg: Vector3 = spec.tails_pos[b2] - spec.heads_pos[b2]
	var tip_dir: Vector3 = (rest_hand + droop).normalized().slerp(rest_seg.normalized(), near).normalized()
	# Longueur réelle du segment au repos (le planificateur a pu relever le bout au-dessus du sol).
	var tip: Vector3 = wrist + tip_dir * rest_seg.length()
	tip.y = maxf(tip.y, 0.02)
	var ref_q: Quaternion = Quaternion(d1.basis.orthonormalized()).slerp(Quaternion.IDENTITY, near)
	an.deltas[b0] = d0
	an.deltas[b1] = d1
	an.deltas[b2] = PMPose.seg_delta(spec, b2, wrist, tip, Basis(ref_q))


## Par os : profondeur de sa géométrie de repos sous la tête de l'os (bone_below, m ≥ 0) et rayon
## maximal autour de lui (bone_thick). Sert à garder mains et chaînes au-dessus du sol.
static func measure_geometry(an: PMAnimator) -> void:
	var spec: PMBodySpec = an.spec
	var n: int = spec.bone_count()
	an.bone_below.resize(n)
	an.bone_below.fill(0.0)
	an.bone_thick.resize(n)
	an.bone_thick.fill(0.0)
	for pr: PMBodySpec.Prim in spec.prims:
		var nb: int = pr.seg_bones.size()
		if pr.surface == 1 or nb == 0 or pr.op != PMBodySpec.Prim.Op.UNION:
			continue
		var ell: float = maxf(pr.axes.x.length(), maxf(pr.axes.y.length(), pr.axes.z.length()))
		for i: int in pr.points.size():
			var b: int = pr.seg_bones[mini(i, nb - 1)]
			if b < 0 or b >= n:
				continue
			var r: float = ell if pr.type == PMBodySpec.Prim.Type.ELLIPSOID else (pr.radii[i] if i < pr.radii.size() else 0.0)
			an.bone_below[b] = maxf(an.bone_below[b], spec.heads_pos[b].y - (pr.points[i].y - r))
			an.bone_thick[b] = maxf(an.bone_thick[b], r)
