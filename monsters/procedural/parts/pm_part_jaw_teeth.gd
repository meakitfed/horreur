extends PMPart
## Mâchoire et rangées de dents irrégulières : dents courbées vers la gorge, longueurs inégales,
## crocs, dents manquantes ou cassées, teinte jaunie variable. Structurelle (toute tête a des
## dents) ; en signature (« jaw_teeth ») : dents plus longues et plus nombreuses, seconde rangée
## intérieure et bourrelets de gencive. Mandibules (tête fendue) : dents sur leur face interne.

const HS := PMGeneTable.HeadShape


func id() -> StringName:
	return &"jaw_teeth"


func detail() -> StringName:
	return &"jaw_teeth"


func structural() -> bool:
	return true


func fits(pl: PMBodyPlanner) -> bool:
	for h: PMBodySpec.Head in pl.spec.heads:
		if not h.jaws.is_empty():
			return true
	return false


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	for h: PMBodySpec.Head in pl.spec.heads:
		if h.jaws.is_empty():
			continue
		if pl.p.head_shape == HS.SPLIT:
			_mandibles(pl, ctx, h)
		else:
			_jaw(pl, ctx, h)


## Rayon du crâne (PMPlannerHeads : radius_a de l'os de tête = hr × 0,8).
static func _hr(pl: PMBodyPlanner, h: PMBodySpec.Head) -> float:
	return pl.spec.radius_a[h.head] / 0.8


func _count(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> int:
	var n: int = TUNING.teeth_min + int(pl.p.jaw * float(TUNING.teeth_per_jaw))
	return clampi(int(round(float(n) * ctx.scale)), 2, 28)


func _jaw(pl: PMBodyPlanner, ctx: PMPart.Ctx, h: PMBodySpec.Head) -> void:
	var spec: PMBodySpec = pl.spec
	var p: PMPhenotype = pl.p
	var hb: int = h.head
	var jb: int = h.jaws[0]
	var f: Basis = spec.bone_frame(hb)
	var hr: float = _hr(pl, h)
	var hstart: Vector3 = spec.heads_pos[hb]
	var htip: Vector3 = spec.tails_pos[hb]
	var hinge: Vector3 = spec.heads_pos[jb]
	var jtip: Vector3 = spec.tails_pos[jb]
	var jaw_r: float = hr * lerpf(0.32, 0.5, p.jaw)
	var length: float = hr * lerpf(TUNING.tooth_len_min, TUNING.tooth_len_max, p.jaw) * sqrt(ctx.scale)
	var width: float = hr * TUNING.tooth_width * sqrt(ctx.scale)
	var per_side: int = maxi(_count(pl, ctx) / 2, 1)
	var throat: Vector3 = -f.y
	for side: float in [-1.0, 1.0]:
		var gum_up := PackedVector3Array()
		var gum_low := PackedVector3Array()
		for i: int in per_side:
			var u: float = 0.25 + 0.7 * (float(i) + 0.5) / float(per_side)
			var flare: float = 1.1 - u * 0.5
			var fang: bool = i == per_side - 2
			var up_at: Vector3 = hstart.lerp(htip, u) - f.z * hr * 0.42 + f.x * side * hr * 0.45 * flare
			var low_at: Vector3 = hinge.lerp(jtip, u) + f.z * jaw_r * 0.4 + f.x * side * jaw_r * 0.8 * flare
			gum_up.append(up_at)
			gum_low.append(low_at)
			var l: float = length * (TUNING.fang_scale if fang else 1.0)
			_tooth(pl, ctx, hb, up_at, -f.z, throat - f.x * side * 0.3, l, width)
			_tooth(pl, ctx, jb, low_at, f.z, throat - f.x * side * 0.3, l * 0.85, width)
			if ctx.signature:
				# Seconde rangée, plus petite, en retrait vers l'intérieur de la gueule.
				var s: float = TUNING.inner_row_scale
				var in_up: Vector3 = up_at - f.x * side * hr * 0.14 + throat * hr * 0.06
				var in_low: Vector3 = low_at - f.x * side * jaw_r * 0.25 + throat * hr * 0.06
				_tooth(pl, ctx, hb, in_up, -f.z, throat, length * s, width * s)
				_tooth(pl, ctx, jb, in_low, f.z, throat, length * s * 0.85, width * s)
		if ctx.signature and per_side >= 2:
			_gum(pl, hb, gum_up, hr)
			_gum(pl, jb, gum_low, hr)


func _mandibles(pl: PMBodyPlanner, ctx: PMPart.Ctx, h: PMBodySpec.Head) -> void:
	var spec: PMBodySpec = pl.spec
	var f: Basis = spec.bone_frame(h.head)
	var hr: float = _hr(pl, h)
	var length: float = hr * lerpf(TUNING.tooth_len_min, TUNING.tooth_len_max, pl.p.jaw) * sqrt(ctx.scale)
	var width: float = hr * TUNING.tooth_width * sqrt(ctx.scale)
	var per_jaw: int = maxi(_count(pl, ctx) / 2, 1)
	for jb: int in h.jaws:
		var hinge: Vector3 = spec.heads_pos[jb]
		var tip: Vector3 = spec.tails_pos[jb]
		var side: float = signf((hinge - spec.heads_pos[h.head]).dot(f.x))
		if side == 0.0:
			side = 1.0
		for k: int in per_jaw:
			var at: Vector3 = hinge.lerp(tip, 0.2 + 0.7 * float(k) / float(per_jaw))
			_tooth(pl, ctx, jb, at, -f.x * side, -spec.bone_dir(jb), length * lerpf(1.0, 0.6, float(k) / float(per_jaw)), width)


## Une dent : racine dans la gencive, corps courbé vers « back » (la gorge), pointe fine ;
## parfois absente, parfois cassée (bout émoussé).
func _tooth(pl: PMBodyPlanner, ctx: PMPart.Ctx, bone: int, base: Vector3, out_dir: Vector3, back: Vector3,
		length: float, width: float) -> void:
	var missing: bool = ctx.rng.randf() < TUNING.tooth_missing_chance
	var broken: bool = ctx.rng.randf() < TUNING.tooth_broken_chance
	var l: float = length * jitter(ctx, TUNING.tooth_irregularity)
	var w: float = width * jitter(ctx, 0.25)
	var tilt: Vector3 = perp(out_dir, back) * ctx.rng.randf_range(-0.15, 0.35) \
			+ perp(out_dir, back.cross(out_dir)) * ctx.rng.randf_range(-0.2, 0.2)
	var yellow: float = ctx.rng.randf_range(0.0, 0.35)
	if missing:
		return
	var d: Vector3 = (out_dir + tilt).normalized()
	var bk: Vector3 = perp(d, back)
	var cut: float = ctx.rng.randf_range(0.45, 0.65) if broken else 1.0
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var prof: Array[Vector2] = [Vector2(-0.12, 1.0), Vector2(0.15, 0.95), Vector2(0.45, 0.68),
			Vector2(0.75, 0.36), Vector2(1.0, 0.0)]
	for v: Vector2 in prof:
		var s: float = minf(v.x, cut)
		pts.append(base + d * l * s + bk * l * 0.22 * s * s)
		radii.append(w * (v.y if v.x <= cut else lerpf(0.4, 0.3, cut)))
		if v.x >= cut:
			break
	var root_col: Color = pl.tooth.lerp(pl.gum, 0.35).darkened(0.2)
	var tip_col: Color = pl.tooth.lerp(Color(0.55, 0.45, 0.25), yellow)
	rigid_tube(pl, bone, pts, radii, root_col, tip_col, KERATIN, 6, 2)


## Bourrelet de gencive le long d'une rangée (signature : gencives retroussées).
func _gum(pl: PMBodyPlanner, bone: int, pts: PackedVector3Array, hr: float) -> void:
	var radii := PackedFloat32Array()
	for i: int in pts.size():
		radii.append(hr * TUNING.gum_radius * (1.0 if i > 0 and i < pts.size() - 1 else 0.6))
	var g: Prim = rigid_tube(pl, bone, pts, radii, pl.gum, pl.gum.darkened(0.25), TISSUE, 7, 2)
	g.cap_start = true
