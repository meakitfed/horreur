extends PMPart
## Pédoncules oculaires (yeux « sur tiges ») : tige annelée en S qui s'affine, coupe de chair
## (paupière) autour du globe au bout. L'os de tige est une chaîne animée (PMBodySpec.Chain STALK).
## Structurelle : construite quand les yeux sont placés sur tiges et qu'il y a une tête.

const E := PMGeneTable.Eyes


func id() -> StringName:
	return &"eye_stalk"


func detail() -> StringName:
	return &"eyes"


func structural() -> bool:
	return true


func fits(pl: PMBodyPlanner) -> bool:
	return pl.p.eye_place == E.STALKS and pl.p.eye_count > 0 and not pl.spec.heads.is_empty()


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var p: PMPhenotype = pl.p
	var per_head: int = maxi(1, int(ceil(float(p.eye_count) / float(maxi(p.head_count, 1)))))
	for head: PMBodySpec.Head in pl.spec.heads:
		for i: int in per_head:
			_stalk(pl, ctx, head, i, per_head)


func _stalk(pl: PMBodyPlanner, ctx: PMPart.Ctx, head: PMBodySpec.Head, i: int, count: int) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var theta: float = (float(i) - float(count - 1) * 0.5) * 0.5
	var sp: Array[Vector3] = spec.surface_point(head.head, 0.55, theta)
	var length: float = (TUNING.stalk_len_min + TUNING.stalk_len_rand * ctx.rng.randf()) * p.scale
	var dir: Vector3 = (sp[1] + Vector3.UP * 0.8).normalized()
	var tip: Vector3 = sp[0] + dir * length
	var sb: int = spec.add_bone("stalk", K.STALK, sp[0], tip, head.head, p.eye_size * 0.35, p.eye_size * 0.3)
	var ch := PMBodySpec.Chain.new()
	ch.bones = PackedInt32Array([sb])
	ch.anchor = head.head
	ch.kind = K.STALK
	ch.amplitude = 0.35
	ch.frequency = 1.3 + ctx.rng.randf()
	ch.phase = ctx.rng.randf() * TAU
	ch.ground_clamp = false
	spec.chains.append(ch)
	# Tige en S, annelée (rayons alternés), plus épaisse à la base.
	var bend: Vector3 = perp(dir, Vector3.RIGHT.rotated(Vector3.UP, ctx.rng.randf() * TAU))
	var n: int = maxi(TUNING.stalk_points, 3)
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k: int in n:
		var u: float = float(k) / float(n - 1)
		pts.append(sp[0].lerp(tip, u) + bend * sin(u * TAU) * length * 0.08)
		var ring: float = 1.0 + (0.12 if k % 2 == 0 else -0.08)
		radii.append(p.eye_size * lerpf(0.55, 0.3, u) * ring)
	var stalk: Prim = rigid_tube(pl, sb, pts, radii, pl.skin, pl.dark, FLESH, 6, 2)
	stalk.cap_start = false
	stalk.cap_end = false
	# Coupe de chair (paupière) derrière le globe.
	var size: float = p.eye_size * 1.1
	var eye_at: Vector3 = tip + dir * p.eye_size * 0.6
	var f: Basis = PMBodySpec.frame_for(dir)
	rigid_ellipsoid(pl, sb, eye_at - dir * size * 0.35, Basis(f.x * size * 1.15, f.y * size * 0.8, f.z * size * 1.15),
			pl.skin.lerp(pl.dark, 0.4), FLESH)
	PMPlannerHeads.eyeball(pl, sb, eye_at, dir, size)
