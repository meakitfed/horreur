extends PMPart
## Lambeaux de tissu (détail « rags ») : bandes plates déchirées autour du bassin et, pour une part,
## pendant des bras ; largeur irrégulière (effilochée), légère torsion, bout en pointe déchirée,
## teinte de tissu sale variable d'une bande à l'autre.


func id() -> StringName:
	return &"rags"


func detail() -> StringName:
	return &"rags"


func fits(pl: PMBodyPlanner) -> bool:
	return not pl.spec.spine.is_empty()


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var cloth := Color(0.2, 0.18, 0.15).lerp(Color(0.32, 0.3, 0.27), ctx.rng.randf())
	var arms: Array[PMBodySpec.Limb] = []
	for limb: PMBodySpec.Limb in spec.limbs:
		if not limb.walking:
			arms.append(limb)
	var count: int = int(float(TUNING.rag_count_min + ctx.rng.randi_range(0, TUNING.rag_count_rand)) * ctx.scale)
	var b: int = spec.spine[0]
	for i: int in count:
		var on_arm: bool = not arms.is_empty() and ctx.rng.randf() < TUNING.rag_arm_share
		var length: float = (TUNING.rag_len_min + TUNING.rag_len_rand * ctx.rng.randf()) * p.scale
		var tint: Color = cloth.lerp(Color(0.12, 0.1, 0.08), ctx.rng.randf() * 0.5)
		if on_arm:
			var limb: PMBodySpec.Limb = arms[ctx.rng.randi_range(0, arms.size() - 1)]
			var ab: int = limb.bones[ctx.rng.randi_range(0, 1)]
			var sp: Array[Vector3] = spec.surface_point(ab, ctx.rng.randf_range(0.2, 0.8), ctx.rng.randf_range(-PI, PI), 0.05)
			_strip(pl, ctx, ab, sp[0], sp[1], length * 0.6, tint)
		else:
			var a: float = TAU * float(i) / float(maxi(count, 1)) + ctx.rng.randf_range(-0.2, 0.2)
			var sp2: Array[Vector3] = spec.surface_point(b, ctx.rng.randf_range(0.3, 0.9), a, 0.05)
			_strip(pl, ctx, b, sp2[0], sp2[1], length, tint)


## Une bande : suit la peau puis pend ; largeur effilochée ; aplatie dans le plan de la peau.
func _strip(pl: PMBodyPlanner, ctx: PMPart.Ctx, bone: int, top: Vector3, normal: Vector3, length: float, col: Color) -> void:
	var w: float = TUNING.rag_width * pl.p.scale
	var bottom: Vector3 = top + normal * 0.04 * pl.p.scale + Vector3.DOWN * length
	bottom.y = maxf(bottom.y, 0.04)
	var sway: Vector3 = perp(Vector3.DOWN, normal.cross(Vector3.UP)) * ctx.rng.randf_range(-0.05, 0.05) * pl.p.scale
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var n: int = 5
	for k: int in n:
		var u: float = float(k) / float(n - 1)
		pts.append(top.lerp(bottom, u) + normal * 0.03 * pl.p.scale * sin(u * PI) + sway * u * u)
		# Effiloché : largeur irrégulière, bout déchiré en pointe.
		radii.append(w * lerpf(1.0, 0.55, u) * jitter(ctx, 0.3) * (0.35 if k == n - 1 else 1.0))
	var pr: Prim = rigid_tube(pl, bone, pts, radii, col, col.darkened(0.35), TISSUE, 5, 2)
	pr.ellipse = Vector2(1.0, 0.1)
	pr.up = normal
