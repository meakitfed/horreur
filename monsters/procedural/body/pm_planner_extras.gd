class_name PMPlannerExtras
extends RefCounted
## Ajouts : queue, tentacules, jambes traînées, bouches sur le corps, cornes, épines,
## excroissances, haillons, petits corps de colonie.

const P := PMGeneTable.Plan
const K := PMBodySpec.Kind


static func add_all(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	if p.plan == P.COLONY:
		_pods(pl)
	if p.tail_len > 0.0:
		_tail(pl)
	if p.plan == P.CRAWLER:
		_dragged_legs(pl)
	if p.tentacles > 0:
		_tentacles(pl)
	for i: int in p.body_mouths:
		_body_mouth(pl)
	if p.horns > 0:
		_horns(pl)
	if p.spikes > 0.0:
		_spikes(pl)
	for i: int in p.growths:
		_growth(pl)
	if p.rags:
		_rags(pl)


## Chaîne FK (queue, tentacule, jambe traînée) : os + tube effilé.
static func _chain(pl: PMBodyPlanner, kind: int, anchor: int, start: Vector3, dirs: Array[Vector3], length: float,
		r0: float, r1: float, amplitude: float, col_end: Color) -> PMBodySpec.Chain:
	var spec: PMBodySpec = pl.spec
	var ch := PMBodySpec.Chain.new()
	ch.kind = kind
	ch.anchor = anchor
	ch.amplitude = amplitude
	ch.frequency = lerpf(0.6, 1.8, pl.rng.randf())
	ch.phase = pl.rng.randf() * TAU
	ch.ground_clamp = kind != K.TENTACLE or pl.p.plan != P.FLOATER
	var pts := PackedVector3Array([start])
	var radii := PackedFloat32Array([r0])
	var seg: float = length / float(dirs.size())
	var pt: Vector3 = start
	var prev: int = anchor
	for i: int in dirs.size():
		var nxt: Vector3 = pt + dirs[i].normalized() * seg
		if ch.ground_clamp:
			nxt.y = maxf(nxt.y, lerpf(r0, r1, float(i + 1) / float(dirs.size())) * 0.9)
		var rr: float = lerpf(r0, r1, float(i + 1) / float(dirs.size()))
		var b: int = spec.add_bone("chain", kind, pt, nxt, prev, radii[radii.size() - 1], rr)
		ch.bones.append(b)
		pts.append(nxt)
		radii.append(rr)
		prev = b
		pt = nxt
	var tube: PMBodySpec.Prim = spec.add_tube(pts, radii, ch.bones, pl.skin, col_end, 8, 3)
	tube.cap_start = false
	spec.chains.append(ch)
	return ch


static func _tail(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var dirs: Array[Vector3] = []
	var n: int = 4
	for i: int in n:
		dirs.append(pl.tail_dir.slerp(Vector3(0.0, -0.35, -1.0).normalized(), float(i) / float(n)))
	_chain(pl, K.TAIL, pl.hip_bone, pl.tail_base + pl.tail_dir * p.girth * 0.5, dirs, p.tail_len,
			p.girth * 0.45, p.girth * 0.05, 0.35, pl.dark)


static func _dragged_legs(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	for side: float in [-1.0, 1.0]:
		if p.missing_limb and side > 0.0:
			continue
		var start: Vector3 = pl.tail_base + Vector3(side * p.girth * 0.6, -p.girth * 0.3, 0.0)
		var dirs: Array[Vector3] = [Vector3(side * 0.25, -0.3, -1.0), Vector3(side * 0.1, -0.1, -1.0), Vector3(0.0, 0.0, -1.0)]
		_chain(pl, K.DRAG, pl.hip_bone, start, dirs, p.leg_len, p.leg_thick * 1.1, p.leg_thick * 0.45, 0.12, pl.dark)


static func _tentacles(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	for i: int in p.tentacles:
		var anchor: int
		var start: Vector3
		var dir: Vector3
		var length: float = (0.4 + 0.7 * pl.rng.randf()) * p.scale
		if p.plan == P.FLOATER:
			anchor = pl.spec.spine[0]
			var a: float = TAU * float(i) / float(p.tentacles)
			start = pl.joints[0] + Vector3(cos(a), 0.0, sin(a)) * p.girth * 0.5
			dir = Vector3(cos(a) * 0.2, -1.0, sin(a) * 0.2)
			length = minf(length * 1.4, pl.hover - 0.08)
		elif not pl.spec.heads.is_empty() and pl.rng.randf() < 0.55:
			# Barbe de tentacules sous la mâchoire.
			var head: PMBodySpec.Head = pl.spec.heads[i % pl.spec.heads.size()]
			anchor = head.head
			var sp: Array[Vector3] = pl.spec.surface_point(head.head, pl.rng.randf_range(0.4, 0.9), PI + pl.rng.randf_range(-0.9, 0.9))
			start = sp[0]
			dir = (sp[1] + Vector3.DOWN).normalized()
			length *= 0.6
		else:
			anchor = pl.spec.spine[pl.rng.randi_range(0, pl.spec.spine.size() - 1)]
			var sp2: Array[Vector3] = pl.spec.surface_point(anchor, pl.rng.randf_range(0.2, 0.8), pl.rng.randf_range(-1.8, 1.8))
			start = sp2[0]
			dir = (sp2[1] * 1.5 + Vector3.DOWN * 0.3).normalized()
		var dirs: Array[Vector3] = []
		for k: int in 5:
			dirs.append(dir.slerp(Vector3.DOWN, float(k) * 0.12))
		_chain(pl, K.TENTACLE, anchor, start, dirs, length, p.girth * 0.16 + 0.01, 0.004, 0.6, pl.dark.lerp(pl.gum, 0.4))


static func _body_mouth(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var b: int = spec.spine[pl.rng.randi_range(0, spec.spine.size() - 1)]
	var theta: float = pl.rng.randf_range(0.9, 2.2) * (-1.0 if pl.rng.randf() < 0.5 else 1.0)
	if p.head_count == 0 and spec.mouths.is_empty():
		b = pl.chest_bone
		theta = PI * 0.5 if p.plan == P.BIPED or p.plan == P.TRIPOD else 0.0
	var sp: Array[Vector3] = spec.surface_point(b, pl.rng.randf_range(0.35, 0.75), theta, -0.05)
	var size: float = p.girth * lerpf(0.35, 0.7, pl.rng.randf())
	var mb: int = spec.add_bone("mouth", K.MOUTH, sp[0], sp[0] + sp[1] * size * 0.5, b, size, size)
	spec.mouths.append(mb)
	var f: Basis = PMBodySpec.frame_for(sp[1], spec.bone_dir(b))
	# f.y = normale, f.z = le long de l'os : la fente s'ouvre selon f.x.
	spec.add_ellipsoid(mb, sp[0], Basis(f.x * size * 0.35, f.y * size * 0.25, f.z * size * 0.9), Color(0.08, 0.0, 0.0))
	for lip: float in [-1.0, 1.0]:
		var c: Vector3 = sp[0] + f.x * lip * size * 0.38
		spec.add_ellipsoid(mb, c, Basis(f.x * size * 0.22, f.y * size * 0.28, f.z * size), pl.gum)
		for k: int in 5:
			var at: Vector3 = c + f.z * size * (float(k) - 2.0) * 0.35 + f.y * size * 0.12
			spec.add_spike(mb, at, at - f.x * lip * size * 0.32, size * 0.06, pl.tooth)


static func _horn_bone(pl: PMBodyPlanner) -> int:
	if not pl.spec.heads.is_empty():
		return pl.spec.heads[0].head
	return pl.chest_bone


static func _horns(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var length: float = (0.12 + 0.35 * pl.rng.randf()) * p.scale
	var bones: Array[int] = []
	for h: PMBodySpec.Head in pl.spec.heads:
		bones.append(h.head)
	if bones.is_empty():
		bones.append(pl.chest_bone)
	for b: int in bones:
		var thetas: PackedFloat32Array = [0.0]
		if p.horns == 2:
			thetas = PackedFloat32Array([-0.6, 0.6])
		elif p.horns >= 3:
			thetas = PackedFloat32Array([-0.5, 0.5, -1.1, 1.1])
		for i: int in thetas.size():
			var t: float = 0.35 if i < 2 else 0.15
			var sp: Array[Vector3] = pl.spec.surface_point(b, t, thetas[i], -0.15)
			var dir: Vector3 = (sp[1] + Vector3.UP * 0.3 - pl.spec.bone_dir(b) * 0.5).normalized()
			var l: float = length * pl.asym_factor() * (0.7 if i >= 2 else 1.0)
			var curve: Vector3 = (-pl.spec.bone_dir(b) * 0.6 + Vector3.DOWN * 0.2) * l * 0.4
			pl.spec.add_spike(b, sp[0], sp[0] + dir * l, l * 0.16, pl.horn, curve)


static func _spikes(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var length: float = (0.04 + 0.16 * p.spikes) * p.scale
	for b: int in pl.spec.spine:
		var count: int = maxi(1, int(pl.spec.bone_len(b) / (0.12 * p.scale)))
		for k: int in count:
			var t: float = (float(k) + 0.5) / float(count)
			var theta: float = 0.0 if p.plan != P.BIPED and p.plan != P.TRIPOD else PI
			var sp: Array[Vector3] = pl.spec.surface_point(b, t, theta + pl.rng.randf_range(-0.2, 0.2), -0.1)
			var l: float = length * lerpf(0.6, 1.2, pl.rng.randf())
			pl.spec.add_spike(b, sp[0], sp[0] + (sp[1] - pl.spec.bone_dir(b) * 0.4).normalized() * l, l * 0.2, pl.horn)


static func _growth(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var candidates: PackedInt32Array = pl.spec.spine.duplicate()
	for limb: PMBodySpec.Limb in pl.spec.limbs:
		candidates.append(limb.bones[0])
	for h: PMBodySpec.Head in pl.spec.heads:
		candidates.append(h.head)
	var b: int = candidates[pl.rng.randi_range(0, candidates.size() - 1)]
	var sp: Array[Vector3] = pl.spec.surface_point(b, pl.rng.randf_range(0.15, 0.85), pl.rng.randf_range(-PI, PI), -0.2)
	var r: float = maxf(pl.spec.radius_a[b], 0.03) * lerpf(0.4, 0.9, pl.rng.randf())
	var col: Color = pl.skin.lerp(Color(0.55, 0.4, 0.45), 0.5).lightened(0.1)
	if p.skin_type == PMGeneTable.SkinKind.MOLD:
		col = Color(0.55, 0.6, 0.35)
	pl.spec.add_ellipsoid(b, sp[0] + sp[1] * r * 0.4, Basis.from_scale(Vector3(r, r * 0.85, r * 1.1)), col)
	if pl.rng.randf() < 0.5:
		pl.spec.add_ellipsoid(b, sp[0] + sp[1] * r * 0.9, Basis.from_scale(Vector3.ONE * r * 0.45), col.lightened(0.15))


static func _rags(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var cloth := Color(0.2, 0.18, 0.15).lerp(Color(0.32, 0.3, 0.27), pl.rng.randf())
	var b: int = pl.spec.spine[0]
	var count: int = 7 + pl.rng.randi_range(0, 5)
	for i: int in count:
		var a: float = TAU * float(i) / float(count) + pl.rng.randf_range(-0.2, 0.2)
		var sp: Array[Vector3] = pl.spec.surface_point(b, pl.rng.randf_range(0.3, 0.9), a, 0.05)
		var length: float = (0.2 + 0.35 * pl.rng.randf()) * p.scale
		var bottom: Vector3 = sp[0] + sp[1] * 0.04 + Vector3.DOWN * length
		bottom.y = maxf(bottom.y, 0.05)
		var strip: PMBodySpec.Prim = pl.spec.add_tube(PackedVector3Array([sp[0], sp[0].lerp(bottom, 0.5) + sp[1] * 0.03, bottom]),
				PackedFloat32Array([0.07 * p.scale, 0.06 * p.scale, 0.03 * p.scale]), PackedInt32Array([b, b]),
				cloth, cloth.darkened(0.3), 5, 2, 0.5)
		strip.ellipse = Vector2(1.0, 0.12)
		strip.up = sp[1]


static func _pods(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var core: int = pl.hip_bone
	for i: int in p.spine_segs:
		var a: float = TAU * float(i) / float(p.spine_segs) + pl.rng.randf_range(-0.3, 0.3)
		var dist: float = p.scale * lerpf(0.3, 0.75, pl.rng.randf())
		var r: float = p.scale * lerpf(0.09, 0.17, pl.rng.randf())
		var base := Vector3(cos(a) * dist, 0.0, sin(a) * dist)
		var pod: int = spec.add_bone("pod", K.POD, base + Vector3.UP * r * 0.2, base + Vector3.UP * r * 1.8, core, r, r * 0.7)
		spec.pods.append(pod)
		spec.add_ellipsoid(pod, base + Vector3.UP * r, Basis.from_scale(Vector3(r, r * 0.85, r * 1.05)),
				pl.skin.lerp(pl.dark, pl.rng.randf() * 0.4))
		# Cordon qui relie le petit corps au noyau (s'étire quand il saute).
		var cpos: Vector3 = spec.heads_pos[core]
		spec.add_tube(PackedVector3Array([cpos, cpos.lerp(base, 0.5) + Vector3.UP * 0.02, base + Vector3.UP * r * 0.6]),
				PackedFloat32Array([r * 0.25, r * 0.12, r * 0.2]), PackedInt32Array([core, pod]), pl.dark, pl.skin, 6, 3)
		for e: int in p.eye_count:
			var theta: float = (float(e) - float(p.eye_count - 1) * 0.5) * 0.6
			var normal: Vector3 = (Vector3(cos(a), 0.0, sin(a)) * 0.6 + Vector3.UP * 0.5 + Vector3(-sin(a), 0.0, cos(a)) * theta).normalized()
			PMPlannerHeads.eyeball(pl, pod, base + Vector3.UP * r + normal * r * 0.85, normal, p.eye_size * 0.8)
		for leg: int in 4:
			var la: float = a + TAU * float(leg) / 4.0
			var foot := base + Vector3(cos(la), 0.0, sin(la)) * r * 1.2
			spec.add_spike(pod, base + Vector3.UP * r * 0.6 + Vector3(cos(la), 0.0, sin(la)) * r * 0.6, foot, r * 0.12, pl.claw)
