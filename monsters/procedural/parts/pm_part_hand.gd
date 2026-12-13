extends PMPart
## Main à 3-5 doigts articulés au bout des bras (membres non porteurs) : phalanges à jointures
## noueuses, doigts repliés vers la paume, pouce opposé, griffe au bout. Structurelle ; en
## « long_fingers » (signature du Grand Maigre) : 4-5 doigts interminables, à peine repliés.


func id() -> StringName:
	return &"hand"


func detail() -> StringName:
	return &"long_fingers"


func structural() -> bool:
	return true


func fits(pl: PMBodyPlanner) -> bool:
	for limb: PMBodySpec.Limb in pl.spec.limbs:
		if not limb.walking:
			return true
	return false


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var count: int = ctx.rng.randi_range(TUNING.fingers_min, TUNING.fingers_max)
	if ctx.present:
		count = maxi(count, 4)
	for limb: PMBodySpec.Limb in pl.spec.limbs:
		if limb.walking:
			continue
		var stretch: float = TUNING.long_fingers_scale if ctx.present else 1.0
		if ctx.present and not ctx.signature:
			stretch = lerpf(1.0, TUNING.long_fingers_scale, 0.5)
		# Doigts interminables : à peine repliés (curl 0,4 au plus long).
		var curl: float = 1.0 - 0.6 * (stretch - 1.0) / maxf(TUNING.long_fingers_scale - 1.0, 0.01)
		hand(pl, ctx, limb, count, stretch, curl)


## Une main : doigts en éventail depuis le bout de l'os de main. stretch : facteur de longueur ;
## curl : part du repli (1 = repli normal).
static func hand(pl: PMBodyPlanner, ctx: PMPart.Ctx, limb: PMBodySpec.Limb, count: int, stretch: float, curl: float) -> void:
	var spec: PMBodySpec = pl.spec
	var b: int = limb.bones[2]
	var wrist: Vector3 = spec.heads_pos[b]
	var end: Vector3 = spec.tails_pos[b]
	var dir: Vector3 = (end - wrist).normalized()
	var palm: Vector3 = perp(dir, Vector3.DOWN)
	if absf(dir.y) > 0.8:
		# Main pendante : la paume regarde le corps.
		palm = perp(dir, Vector3(-limb.side, 0.0, 0.0) if limb.side != 0.0 else Vector3.BACK)
	var across: Vector3 = dir.cross(palm).normalized()
	var hand_len: float = limb.lengths[2]
	var fr: float = limb.thick * TUNING.finger_radius
	var flen: float = hand_len * TUNING.finger_len * stretch
	var claw_len: float = (TUNING.claw_len_min + pl.p.claws * TUNING.claw_len_claws) * pl.p.scale
	var nail: Color = pl.claw.lerp(pl.dark, 0.3)
	for i: int in count:
		var u: float = (float(i) - float(count - 1) * 0.5) / maxf(float(count - 1), 1.0)
		var base: Vector3 = end - dir * hand_len * 0.2 + across * u * limb.thick * 0.9
		var fan: Vector3 = (dir + across * u * 0.45).normalized()
		var l: float = flen * (1.0 - absf(u) * 0.3) * jitter(ctx, 0.12)
		finger(pl, ctx, b, base, fan, palm, l, fr, curl, claw_len, nail)
	# Pouce : court, côté paume, opposé.
	var tb: Vector3 = wrist.lerp(end, 0.45) + palm * limb.thick * 0.35 + across * limb.thick * 0.4
	var td: Vector3 = (dir * 0.6 + palm * 0.5 + across * 0.4).normalized()
	finger(pl, ctx, b, tb, td, palm, flen * 0.55, fr * 1.1, curl, claw_len * 0.8, nail)


## Doigt à 3 phalanges : jointures renflées (Catmull-Rom sur des rayons alternés), repli
## progressif vers « palm », griffe au bout. Les points restent au-dessus du sol.
static func finger(pl: PMBodyPlanner, ctx: PMPart.Ctx, bone: int, base: Vector3, dir: Vector3, palm: Vector3,
		length: float, fr: float, curl: float, claw_len: float, nail: Color) -> void:
	var pts := PackedVector3Array([base])
	var radii := PackedFloat32Array([fr * 1.05])
	var d: Vector3 = dir
	var axis: Vector3 = dir.cross(palm).normalized()
	var at: Vector3 = base
	var phal: Array[float] = [0.42, 0.33, 0.25]
	for k: int in phal.size():
		var seg: float = length * phal[k]
		var bend: float = TUNING.finger_curl * curl * (0.7 + 0.3 * float(k)) * jitter(ctx, 0.3)
		# Rotation autour de dir × palm : d penche vers la paume.
		d = d.rotated(axis, bend).normalized() if axis.length_squared() > 0.5 else d
		var mid: Vector3 = at + d * seg * 0.5
		at = at + d * seg
		var taper: float = 1.0 - 0.18 * float(k + 1)
		pts.append(mid)
		radii.append(fr * taper * 0.82)
		pts.append(at)
		radii.append(fr * taper * 1.08)  # jointure
	for i: int in pts.size():
		pts[i].y = maxf(pts[i].y, radii[i])
	var skin_end: Color = pl.skin.lerp(pl.dark, 0.35)
	var f: Prim = rigid_tube(pl, bone, pts, radii, pl.skin, skin_end, FLESH, 6, 2)
	f.cap_start = false
	# Griffe : courbée vers la paume.
	var tip: Vector3 = at + d * claw_len
	var hook: Vector3 = tip + palm * claw_len * 0.35
	var cpts := PackedVector3Array([at - d * fr * 0.6, at + d * claw_len * 0.5 + palm * claw_len * 0.08, hook])
	for i: int in cpts.size():
		cpts[i].y = maxf(cpts[i].y, 0.003)
	rigid_tube(pl, bone, cpts, PackedFloat32Array([fr * 0.75, fr * 0.45, 0.0]), nail, nail.lightened(0.15), KERATIN, 5, 2)
