class_name PMPoseChains
extends RefCounted
## Chaînes FK (queue, tentacules, jambes traînées, pédoncules) et petits corps de colonie.
## Chaque segment suit sa direction voulue par ressort amorti en espace monde, plus mou vers le
## bout : la queue traîne derrière un virage puis revient, sans bruit sinusoïdal ajouté.

const K := PMBodySpec.Kind


static func apply(an: PMAnimator) -> void:
	for ch: PMBodySpec.Chain in an.spec.chains:
		_chain(an, ch)
	for i: int in an.spec.pods.size():
		_pod(an, an.spec.pods[i], i)


static func _chain(an: PMAnimator, ch: PMBodySpec.Chain) -> void:
	var spec: PMBodySpec = an.spec
	var anchor: Transform3D = an.deltas[ch.anchor]
	var n: int = ch.bones.size()
	var pt: Vector3 = anchor * spec.heads_pos[ch.bones[0]]
	if ch.ground_clamp and an.bone_thick.size() > ch.bones[0]:
		pt.y = maxf(pt.y, minf(an.bone_thick[ch.bones[0]], spec.heads_pos[ch.bones[0]].y))
	var ref: Basis = anchor.basis
	var tu: PMGaitTuning = an.gait.tuning
	var speed_k: float = 1.0 + an.speed * 1.5
	var amp: float = ch.amplitude * (1.0 + an.excitement)
	if ch.kind == K.TAIL or ch.kind == K.DRAG:
		# Queue au repos : ondulation réduite (elle pend, suit le corps) ; pleine en mouvement.
		amp *= lerpf(tu.tail_idle_wave, 1.0, clampf(an.speed / maxf(an.p.speed, 0.3), 0.0, 1.0))
	if an.actions.reach > 0.0 and ch.kind == K.TENTACLE and an.p.has_fx(&"tentacle_grab"):
		amp *= 0.3  # les tentacules se raidissent vers la cible
	for k: int in n:
		var b: int = ch.bones[k]
		var f: float = float(k + 1) / float(n)
		var phase: float = an.time * ch.frequency * TAU * 0.5 * speed_k + ch.phase - float(k) * 0.7
		var rest_seg: Vector3 = anchor.basis * (spec.tails_pos[b] - spec.heads_pos[b])
		var dir: Vector3 = rest_seg.normalized()
		var side: Vector3 = dir.cross(Vector3.UP)
		if side.length_squared() < 1e-4:
			side = Vector3.RIGHT
		side = side.normalized()
		var up: Vector3 = side.cross(dir).normalized()
		match ch.kind:
			K.TAIL, K.DRAG:
				dir = dir.rotated(up, sin(phase) * amp * f).rotated(side, sin(phase * 0.5) * amp * 0.3 * f)
			K.STALK:
				dir = dir.rotated(up, sin(phase) * amp).rotated(side, cos(phase * 1.3) * amp * 0.6)
			_:
				dir = dir.rotated(up, sin(phase) * amp * f).rotated(side, cos(phase * 0.8) * amp * f)
		if an.actions.reach > 0.0 and ch.kind == K.TENTACLE and an.p.has_fx(&"tentacle_grab") and an.look_weight > 0.0:
			dir = dir.slerp((an.look_local - pt).normalized(), an.actions.reach * 0.8)
		# Retard : ressort plus raide à la base, plus mou au bout.
		var omega: float = lerpf(tu.chain_omega_base, tu.chain_omega_tip, f)
		var lag: Vector3 = an.pivot_inv_basis * an.springs.follow(b, an.pivot_basis * dir, omega, an.pose_dt)
		if lag.length_squared() > 1e-8:
			dir = lag.normalized()
		var nxt: Vector3 = pt + dir * rest_seg.length()
		if ch.ground_clamp:
			# Rayon réel de la géométrie autour de l'os (corps soudé), pas seulement celui de l'os.
			var thick: float = an.bone_thick[b] if an.bone_thick.size() > b else 0.0
			nxt.y = maxf(nxt.y, maxf(spec.radius_b[b] * 0.9, thick))
		var d: Transform3D = PMPose.seg_delta(spec, b, pt, nxt, ref)
		an.deltas[b] = d
		ref = d.basis
		pt = nxt


## Petit corps de colonie : sautille autour de sa place, frémit, suit le noyau.
static func _pod(an: PMAnimator, pod: int, i: int) -> void:
	var spec: PMBodySpec = an.spec
	var hop_rate: float = 1.6 + float(i % 3) * 0.5 + an.speed * 2.0
	var ph: float = an.time * hop_rate * TAU * 0.5 + float(i) * 1.7
	var hop: float = absf(sin(ph)) * (0.04 + 0.12 * clampf(an.speed, 0.0, 1.0) + 0.05 * an.excitement) * an.p.scale
	hop *= 1.0 + an.arch_bounce * an.gait.tuning.arch_boost  # archétype rebondissant
	var drift := Vector3(PMPose.wobble(an.time * 0.5, float(i)), 0.0, PMPose.wobble(an.time * 0.45, float(i) + 3.0)) * 0.08 * an.p.scale
	# Les petits corps traînent derrière quand la colonie avance.
	var lag: Vector3 = -an.velocity_local * 0.12
	var squash: float = 1.0 - 0.25 * (1.0 - absf(sin(ph))) * clampf(an.speed + 0.3, 0.0, 1.0)
	var c: Vector3 = spec.heads_pos[pod]
	var b := Basis.from_scale(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)))
	b = Basis(Vector3.UP, sin(ph * 0.5) * 0.3) * b
	var offset: Vector3 = drift + lag + Vector3.UP * hop
	an.deltas[pod] = Transform3D(b, c + offset - b * c)
