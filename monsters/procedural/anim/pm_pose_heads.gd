class_name PMPoseHeads
extends RefCounted
## Cous et têtes : visée bornée répartie sur le cou, tics, tête penchée, regard au plafond, têtes
## qui se disputent, cou qui s'allonge ; mâchoires et bouches du corps. Regard et mâchoire suivent
## leur cible par ressort amorti (retard, pas de saut) ; tics bruts réservés au pantin.

const MAX_LOOK: float = 1.25


static func apply(an: PMAnimator) -> void:
	var spec: PMBodySpec = an.spec
	var act: PMActions = an.actions
	for hi: int in spec.heads.size():
		var head: PMBodySpec.Head = spec.heads[hi]
		_head(an, head, hi)
	var open: float = maxf(act.mouths, 0.15 + 0.15 * an.life_breath)
	if an.speaking > 0.0 and an.p.has_fx(&"ventriloquist"):
		open = maxf(open, an.speaking * (0.5 + 0.5 * sin(an.time * 17.0)))
	for i: int in spec.mouths.size():
		var mb: int = spec.mouths[i]
		var parent: Transform3D = an.deltas[spec.parents[mb]]
		var axis: Vector3 = an.mouth_axes[i]
		var s: float = 1.0 + open * 1.4
		an.deltas[mb] = PMPose.pivot_delta(parent, spec.heads_pos[mb], PMPose.scale_along(axis, s))


static func _head(an: PMAnimator, head: PMBodySpec.Head, hi: int) -> void:
	var spec: PMBodySpec = an.spec
	var act: PMActions = an.actions
	var anchor: Transform3D = an.deltas[head.anchor]
	var base: Vector3 = anchor * spec.heads_pos[head.neck[0]] if not head.neck.is_empty() else anchor * spec.heads_pos[head.head]
	var rest_dir: Vector3 = (anchor.basis * (spec.tails_pos[head.head] - spec.heads_pos[head.head])).normalized()
	# Cible du regard (espace squelette).
	var desired: Vector3 = rest_dir
	var weight: float = an.look_weight
	if an.look_weight > 0.0:
		var eye: Vector3 = anchor * spec.heads_pos[head.head]
		desired = (an.look_local - eye).normalized()
	# Têtes qui se disputent : chacune se tourne vers sa voisine.
	if act.dispute > 0.0 and spec.heads.size() > 1:
		var other: PMBodySpec.Head = spec.heads[(hi + 1) % spec.heads.size()]
		var mine: Vector3 = anchor * spec.heads_pos[head.head]
		var theirs: Vector3 = anchor * spec.heads_pos[other.head]
		desired = desired.slerp((theirs - mine + Vector3.UP * 0.05).normalized(), act.dispute)
		weight = maxf(weight, act.dispute)
	# Plusieurs têtes sans dispute : chacune garde un peu sa propre direction (écart fixe + vie).
	var tu: PMGaitTuning = an.gait.tuning
	if spec.heads.size() > 1:
		var spread: float = (float(hi) - float(spec.heads.size() - 1) * 0.5) * 0.25
		desired = desired.rotated(Vector3.UP, spread + an.life.x * tu.life_head * (1.0 if hi % 2 == 0 else -1.0))
	else:
		desired = desired.rotated(Vector3.UP, an.life.x * tu.life_head)
	if act.look_up > 0.0:
		desired = desired.slerp((Vector3.UP * 3.0 + rest_dir).normalized(), act.look_up)
		weight = maxf(weight, act.look_up)
	if act.sniff > 0.0:
		desired = desired.slerp((Vector3.DOWN * 2.0 + rest_dir).normalized(), act.sniff)
		weight = maxf(weight, act.sniff)
	if an.hide_face > 0.0:
		desired = desired.slerp((Vector3.DOWN + rest_dir * -0.6).normalized(), an.hide_face)
		weight = maxf(weight, an.hide_face)
	# Tics : claquements de tête chez le pantin ; sinon coups d'œil atténués, lissés par le ressort.
	var tic_axis: Vector3 = anchor.basis.x.normalized()
	var puppet: bool = an.gait.puppet
	if not puppet:
		desired = Basis(Vector3.UP, act.tic_yaw * tu.tic_scale) * (Basis(tic_axis, act.tic_pitch * tu.tic_scale) * desired)
	# Le regard suit sa cible avec retard (ressort amorti en espace monde : la tête garde sa
	# direction quand le corps tourne, puis rattrape).
	var omega: float = lerpf(tu.head_omega, tu.head_omega_excited, clampf(an.excitement, 0.0, 1.0))
	an.springs.follow(head.head, an.pivot_basis * desired.normalized(), omega, an.pose_dt)
	var smooth: Vector3 = an.springs.limit_cone(head.head, (an.pivot_basis * rest_dir).normalized(), MAX_LOOK)
	desired = an.pivot_inv_basis * smooth
	if desired.length_squared() < 1e-8:
		desired = rest_dir
	var q: Quaternion = PMPose.clamp_rotation(PMPose.arc(rest_dir, desired.normalized()), MAX_LOOK, maxf(weight, 0.2))
	if puppet:
		q = Quaternion(Vector3.UP, act.tic_yaw) * Quaternion(tic_axis, act.tic_pitch) * q
	var stretch: float = 1.0
	if an.p.has_fx(&"neck_stretch") and an.look_weight > 0.0:
		stretch = 1.0 + an.p.fx(&"neck_stretch") * an.curious * (0.8 + 0.2 * sin(an.time * 1.3))
	# Cou : rotation répartie, os par os.
	var pt: Vector3 = base
	var ref: Basis = anchor.basis
	var n: int = head.neck.size()
	for k: int in n:
		var b: int = head.neck[k]
		var frac: float = float(k + 1) / float(n + 1)
		var qk: Quaternion = Quaternion.IDENTITY.slerp(q, frac)
		var seg: Vector3 = Basis(qk) * (anchor.basis * (spec.tails_pos[b] - spec.heads_pos[b])) * stretch
		var nxt: Vector3 = pt + seg
		var d: Transform3D = PMPose.seg_delta(spec, b, pt, nxt, ref, stretch != 1.0)
		an.deltas[b] = d
		ref = d.basis.orthonormalized() if stretch != 1.0 else d.basis
		pt = nxt
	# Crâne : rotation complète + roulis (tête penchée).
	var hb: int = head.head
	var hdir: Vector3 = Basis(q) * rest_dir
	var hd: Transform3D = PMPose.seg_delta(spec, hb, pt, pt + hdir * spec.bone_len(hb), ref)
	var roll: float = act.head_roll + (an.tremor_noise * 0.6 if hi == 0 else -an.tremor_noise * 0.6)
	if hi > 0:
		roll += an.life.z * tu.life_head * (1.0 if hi % 2 == 0 else -1.0)
	if absf(roll) > 1e-4:
		var rb := Basis(hdir, roll)
		hd = Transform3D(rb * hd.basis, pt - rb * hd.basis * spec.heads_pos[hb])
	an.deltas[hb] = hd
	# Mâchoires.
	var open_target: float = clampf(act.jaw + an.jaw_base + an.speaking * 0.6, 0.0, 1.0)
	var jaw_key: int = head.jaws[0] if not head.jaws.is_empty() else -2 - hi
	var open: float = clampf(an.springs.follow(jaw_key, Vector3(open_target, 0.0, 0.0), tu.jaw_omega, an.pose_dt).x, 0.0, 1.0)
	var max_open: float = lerpf(0.25, 0.95, an.p.jaw)
	for j: int in head.jaws.size():
		var jb: int = head.jaws[j]
		var axis: Vector3 = head.jaw_axes[j].normalized()
		an.deltas[jb] = PMPose.pivot_delta(hd, spec.heads_pos[jb], Basis(axis, -open * max_open))
