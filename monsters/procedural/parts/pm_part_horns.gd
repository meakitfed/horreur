extends PMPart
## Cornes annelées spiralées (détail « horns ») : tube à anneaux (rayons alternés lissés par
## Catmull-Rom) qui s'enroule vers l'arrière (bélier) avec une torsion latérale, bout plus sombre.
## Base noyée dans un bourrelet de chair (soudé au crâne) : la corne sort de la peau.


func id() -> StringName:
	return &"horns"


func detail() -> StringName:
	return &"horns"


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var bones: Array[int] = []
	for h: PMBodySpec.Head in spec.heads:
		bones.append(h.head)
	if bones.is_empty():
		bones.append(pl.chest_bone)
	var length: float = (TUNING.horn_len_min + TUNING.horn_len_rand * ctx.rng.randf()) * p.scale * ctx.scale
	var curl: float = lerpf(TUNING.horn_curl_min, TUNING.horn_curl_max, ctx.rng.randf())
	var twist: float = ctx.rng.randf_range(0.2, 0.7)
	for b: int in bones:
		var thetas := PackedFloat32Array([0.0])
		if p.horns == 2:
			thetas = PackedFloat32Array([-0.6, 0.6])
		elif p.horns >= 3:
			thetas = PackedFloat32Array([-0.5, 0.5, -1.1, 1.1])
		for i: int in thetas.size():
			var t: float = 0.35 if i < 2 else 0.15
			var sp: Array[Vector3] = spec.surface_point(b, t, thetas[i], -0.12)
			var l: float = length * pl.asym_factor() * (0.65 if i >= 2 else 1.0)
			var side: float = signf(thetas[i])
			_horn(pl, ctx, b, sp[0], sp[1], l, curl * (0.8 if i >= 2 else 1.0), twist * side)


func _horn(pl: PMBodyPlanner, ctx: PMPart.Ctx, bone: int, base: Vector3, normal: Vector3, length: float,
		curl: float, twist: float) -> void:
	var spec: PMBodySpec = pl.spec
	var back: Vector3 = -spec.bone_dir(bone)
	var dir: Vector3 = (normal + Vector3.UP * 0.3 + back * 0.4).normalized()
	# Axe d'enroulement : de côté, pour que la corne parte vers l'arrière puis redescende.
	var axis: Vector3 = dir.cross(back)
	axis = axis.normalized() if axis.length_squared() > 1e-6 else perp(dir, Vector3.RIGHT)
	var n: int = maxi(TUNING.horn_points, 6)
	var step: float = length / float(n - 1)
	var r0: float = length * TUNING.horn_base_ratio
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var at: Vector3 = base - dir * r0 * 0.5
	var d: Vector3 = dir
	for k: int in n:
		var u: float = float(k) / float(n - 1)
		pts.append(at)
		var ring: float = 1.0 + TUNING.horn_ring_depth * (1.0 if k % 2 == 0 else -1.0) * (1.0 - u)
		radii.append(r0 * pow(1.0 - u, 0.85) * ring)
		d = d.rotated(axis, curl / float(n - 1)).rotated(dir, twist / float(n - 1)).normalized()
		at += d * step
	radii[n - 1] = 0.0
	var col_tip: Color = pl.horn.darkened(0.45)
	rigid_tube(pl, bone, pts, radii, pl.horn, col_tip, KERATIN, 8, 2)
	# Bourrelet de chair à la base (soudé : la corne sort de la peau).
	var boss: Prim = spec.add_ellipsoid(bone, base, Basis.from_scale(Vector3.ONE * r0 * 1.25), pl.skin.lerp(pl.dark, 0.2))
	boss.mask = FLESH
