extends PMPart
## Plaques dorsales (détail « spikes », groupe « dos » : plaques OU épines) : lames plates en losange
## dressées sur la ligne du dos, en deux rangées décalées légèrement inclinées vers l'extérieur ;
## plus hautes au milieu du dos. Pas pour les corps sans dos net (colonie, flottant).

const P := PMGeneTable.Plan


func id() -> StringName:
	return &"plates"


func detail() -> StringName:
	return &"spikes"


func group() -> StringName:
	return &"dorsal"


func group_weight(_pl: PMBodyPlanner) -> float:
	return TUNING.plate_weight


func fits(pl: PMBodyPlanner) -> bool:
	return pl.spec.spine.size() >= 2 and pl.p.plan != P.COLONY and pl.p.plan != P.FLOATER


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var height: float = TUNING.plate_height * p.scale * ctx.scale * lerpf(0.7, 1.2, p.spikes)
	var nb: int = spec.spine.size()
	var k: int = 0
	for si: int in nb:
		var b: int = spec.spine[si]
		var count: int = maxi(1, int(spec.bone_len(b) / (TUNING.plate_spacing * p.scale)))
		for j: int in count:
			var t: float = (float(j) + 0.5) / float(count)
			var along: float = (float(si) + t) / float(nb)
			var side: float = -1.0 if k % 2 == 0 else 1.0
			k += 1
			var sp: Array[Vector3] = spec.surface_point(b, t, side * 0.18, -0.08)
			var h: float = height * (0.45 + 0.75 * sin(PI * clampf(along, 0.05, 0.95))) * jitter(ctx, 0.15)
			_plate(pl, b, sp[0], sp[1], spec.bone_dir(b), side, h)


## Lame plate : tube aplati (Prim.ellipse) dont le plat contient l'axe de l'os.
static func _plate(pl: PMBodyPlanner, bone: int, base: Vector3, normal: Vector3, along: Vector3, side: float, h: float) -> void:
	var side_axis: Vector3 = normal.cross(along).normalized()
	var up: Vector3 = (normal + side_axis * side * 0.25 - along * 0.15).normalized()
	var w: float = h * 0.55
	var pts := PackedVector3Array([base - up * h * 0.15, base + up * h * 0.3, base + up * h * 0.7, base + up * h])
	var radii := PackedFloat32Array([w * 0.7, w, w * 0.6, 0.0])
	var col: Color = pl.horn.lerp(pl.dark, 0.45)
	var pr: Prim = rigid_tube(pl, bone, pts, radii, col, col.lightened(0.2), KERATIN, 8, 2)
	# Repère transporté du tube : « normal » de départ = pr.up ; ellipse.y le long de l'os (large),
	# ellipse.x sur le côté (fin).
	pr.up = along
	pr.ellipse = Vector2(0.14, 1.0)
