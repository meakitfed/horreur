class_name PMPoseLimbs
extends RefCounted
## Pose des membres : jambes porteuses (appuis du PMGait + IK deux os), bras (balancier, attaque,
## se gratter, compter ses doigts, se cacher le visage).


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


static func _leg(an: PMAnimator, limb: PMBodySpec.Limb, k: int, inv: Transform3D) -> void:
	var spec: PMBodySpec = an.spec
	var anchor: Transform3D = an.deltas[limb.anchor]
	var b0: int = limb.bones[0]
	var b1: int = limb.bones[1]
	var b2: int = limb.bones[2]
	var hip: Vector3 = anchor * spec.heads_pos[b0]
	var foot: Vector3 = an.gait.foot_local(k, inv) if an.gait.initialized else limb.home
	var rest_wrist: Vector3 = spec.heads_pos[b2]
	var rest_toe: Vector3 = spec.tails_pos[b2]
	var lift: float = foot.y
	foot.y = 0.0
	if an.gait.ground.is_valid() and an.gait.initialized:
		# Sol réel : l'appui garde sa hauteur (repère du corps), la levée vient du pas.
		lift = an.gait.lift[k]
		foot.y = an.gait.foot_local(k, inv).y - lift
	# Appui de repos -> cheville : même décalage qu'au repos, levé pendant le pas.
	var ankle: Vector3 = foot + (rest_wrist - limb.home) + Vector3.UP * lift
	var toe: Vector3 = foot + (rest_toe - limb.home) + Vector3.UP * lift * 0.7
	var pole: Vector3 = anchor.basis * limb.pole
	var knee: Vector3 = MonsterIK.two_bone_ik(hip, ankle, limb.lengths[0], limb.lengths[1], pole)
	var reach: float = limb.lengths[0] + limb.lengths[1]
	if hip.distance_to(ankle) > reach:
		ankle = hip + (ankle - hip).normalized() * reach * 0.999
	var d0: Transform3D = PMPose.seg_delta(spec, b0, hip, knee, anchor.basis)
	var d1: Transform3D = PMPose.seg_delta(spec, b1, knee, ankle, d0.basis)
	var toe_dir: Vector3 = (toe - ankle).normalized()
	var d2: Transform3D = PMPose.seg_delta(spec, b2, ankle, ankle + toe_dir * limb.lengths[2], d1.basis)
	an.deltas[b0] = d0
	an.deltas[b1] = d1
	an.deltas[b2] = d2


static func _arm(an: PMAnimator, limb: PMBodySpec.Limb, li: int) -> void:
	var spec: PMBodySpec = an.spec
	var act: PMActions = an.actions
	var anchor: Transform3D = an.deltas[limb.anchor]
	var b0: int = limb.bones[0]
	var b1: int = limb.bones[1]
	var b2: int = limb.bones[2]
	var shoulder: Vector3 = anchor * spec.heads_pos[b0]
	var reach: float = limb.lengths[0] + limb.lengths[1]
	var hand: Vector3 = anchor * spec.heads_pos[b2]
	# Balancier pendant la marche + lente dérive à l'arrêt.
	var swing: float = sin(an.walk_phase + limb.phase) * clampf(an.speed / 1.5, 0.0, 1.0) * reach * 0.25
	hand += anchor.basis * Vector3(0.0, 0.0, swing)
	hand += Vector3(PMPose.wobble(an.time * 0.6, float(li)), PMPose.wobble(an.time * 0.5, float(li) + 4.0), 0.0) * reach * 0.03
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
	hand.y = maxf(hand.y, 0.04)
	var dist: float = shoulder.distance_to(hand)
	if dist > reach * 0.999:
		hand = shoulder + (hand - shoulder) * (reach * 0.999 / dist)
	var pole: Vector3 = anchor.basis * limb.pole
	var elbow: Vector3 = MonsterIK.two_bone_ik(shoulder, hand, limb.lengths[0], limb.lengths[1], pole)
	var d0: Transform3D = PMPose.seg_delta(spec, b0, shoulder, elbow, anchor.basis)
	var d1: Transform3D = PMPose.seg_delta(spec, b1, elbow, hand, d0.basis)
	# Main dans le prolongement de l'avant-bras, qui pend un peu, doigts qui frémissent.
	var rest_hand: Vector3 = (d1.basis * (spec.tails_pos[b2] - spec.heads_pos[b2])).normalized()
	var droop: Vector3 = Vector3.DOWN * (0.3 + 0.15 * sin(an.time * 2.0 + float(li)))
	var tip: Vector3 = hand + (rest_hand + droop).normalized() * limb.lengths[2]
	tip.y = maxf(tip.y, 0.02)
	an.deltas[b0] = d0
	an.deltas[b1] = d1
	an.deltas[b2] = PMPose.seg_delta(spec, b2, hand, tip, d1.basis)
