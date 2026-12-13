extends PMPart
## Articulations de poupée (détail « ball_joints », signature du Pantin de cire) : boule lisse aux
## épaules / hanches, coudes / genoux et poignets / chevilles, cerclée d'un joint sombre (ligne de
## moulage) perpendiculaire au membre ; boule au cou. Matière mi-kératine : aspect cire / plastique.


func id() -> StringName:
	return &"ball_joints"


func detail() -> StringName:
	return &"ball_joints"


func fits(pl: PMBodyPlanner) -> bool:
	return not pl.spec.limbs.is_empty() or not pl.spec.heads.is_empty()


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var spec: PMBodySpec = pl.spec
	var col: Color = pl.skin.lightened(0.08)
	var seam: Color = pl.dark.darkened(0.5)
	for limb: PMBodySpec.Limb in spec.limbs:
		var t: float = limb.thick
		# Racine, coude / genou, poignet / cheville : la boule rapetisse le long du membre.
		var sizes: Array[float] = [1.15, 0.85, 0.6]
		for k: int in 3:
			var b: int = limb.bones[k]
			var parent: int = limb.anchor if k == 0 else limb.bones[k - 1]
			var c: Vector3 = spec.heads_pos[b]
			var r: float = t * sizes[k] * TUNING.ball_scale * sqrt(ctx.scale)
			if c.y < r:
				continue  # boule qui toucherait le sol (cheville basse)
			rigid_ellipsoid(pl, b, c, Basis.from_scale(Vector3.ONE * r), col, TISSUE, parent)
			_seam(pl, b, c, spec.bone_dir(b), r, seam)
	for h: PMBodySpec.Head in spec.heads:
		if h.neck.is_empty():
			continue
		var nb: int = h.neck[h.neck.size() - 1]
		var r2: float = spec.radius_b[nb] * 1.25 * TUNING.ball_scale
		rigid_ellipsoid(pl, h.head, spec.tails_pos[nb], Basis.from_scale(Vector3.ONE * r2), col, TISSUE, nb)
		_seam(pl, h.head, spec.tails_pos[nb], spec.bone_dir(nb), r2, seam)


## Joint de moulage : anneau fin autour de la boule, dans le plan perpendiculaire à l'os.
static func _seam(pl: PMBodyPlanner, bone: int, c: Vector3, axis: Vector3, r: float, col: Color) -> void:
	var u: Vector3 = perp(axis, Vector3.UP if absf(axis.y) < 0.9 else Vector3.BACK)
	var v: Vector3 = axis.cross(u).normalized()
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var n: int = 9
	for k: int in n:
		var a: float = TAU * float(k) / float(n - 1)
		pts.append(c + (u * cos(a) + v * sin(a)) * r * 1.0)
		radii.append(r * TUNING.seam_ratio)
	var ring: Prim = rigid_tube(pl, bone, pts, radii, col, col, KERATIN, 5, 2)
	ring.cap_start = false
	ring.cap_end = false
