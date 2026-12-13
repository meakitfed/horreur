class_name PMPlannerHeads
extends RefCounted
## Cous, têtes (5 formes), mâchoires (ou mandibules) et yeux (5 placements). Les dents et les
## pédoncules oculaires sont des pièces (parts/pm_part_jaw_teeth.gd, pm_part_eye_stalk.gd).

const K := PMBodySpec.Kind
const E := PMGeneTable.Eyes
const HS := PMGeneTable.HeadShape


static func add_all(pl: PMBodyPlanner) -> void:
	var p: PMPhenotype = pl.p
	var per_head: int = 0
	if p.head_count > 0 and p.eye_count > 0:
		per_head = maxi(1, int(ceil(float(p.eye_count) / float(p.head_count))))
	for h: int in p.head_count:
		var head: PMBodySpec.Head = _add_head(pl, h)
		if p.eye_place != E.BODY:
			_add_eyes_on_head(pl, head, per_head)
	if p.eye_place == E.BODY or p.head_count == 0:
		_add_eyes_on_body(pl, p.eye_count)
	elif p.eye_place == E.SCATTERED:
		_add_eyes_on_body(pl, maxi(1, p.eye_count / 3))


static func _add_head(pl: PMBodyPlanner, index: int) -> PMBodySpec.Head:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var head := PMBodySpec.Head.new()
	head.index = index
	head.anchor = pl.chest_bone
	var spread: float = float(index) - float(p.head_count - 1) * 0.5
	var yaw: float = spread * 0.55
	var base: Vector3 = pl.neck_base + Vector3(spread * p.girth * 0.8, 0.0, 0.0)
	var ndir: Vector3 = pl.neck_dir.rotated(Vector3.UP, yaw)
	var fwd := Vector3(sin(yaw), -0.12, cos(yaw)).normalized()
	var segs: int = 2 if p.neck_len < 0.35 * p.scale else 4
	var seg_len: float = p.neck_len / float(segs)
	var pts := PackedVector3Array([base])
	var radii := PackedFloat32Array()
	var neck_r: float = maxf(p.girth * 0.42, p.head_size * 0.22)
	radii.append(neck_r * 1.2)
	var prev: int = pl.chest_bone
	var pt: Vector3 = base
	for k: int in segs:
		var d: Vector3 = ndir.slerp(fwd, float(k) / float(segs) * 0.55).normalized()
		var nxt: Vector3 = pt + d * seg_len
		var b: int = spec.add_bone("neck", K.NECK, pt, nxt, prev, neck_r, neck_r * 0.9)
		head.neck.append(b)
		prev = b
		pt = nxt
		pts.append(pt)
		radii.append(neck_r * lerpf(1.0, 0.85, float(k + 1) / float(segs)))
	var neck_tube: PMBodySpec.Prim = spec.add_tube(pts, radii, head.neck, pl.skin, pl.skin, 10, 3)
	neck_tube.cap_start = false
	neck_tube.cap_end = false
	# Crâne.
	var hl: float = p.head_size
	var hr: float = hl * 0.42
	var profile: Array = [0.55, 0.95, 1.0, 0.8, 0.4]
	var ellipse := Vector2(0.9, 1.0)
	match p.head_shape:
		HS.LONG:
			profile = [0.7, 0.9, 0.72, 0.5, 0.34, 0.2]
			hl *= 1.35
			hr *= 0.78
		HS.FLAT:
			profile = [0.6, 0.9, 1.0, 0.9, 0.5]
			ellipse = Vector2(1.5, 0.6)
		HS.BULB:
			profile = [0.95, 1.35, 1.2, 0.7, 0.45, 0.3]
		HS.SPLIT:
			profile = [0.6, 1.0, 0.95, 0.85, 0.7]
			ellipse = Vector2(1.3, 0.8)
	var htip: Vector3 = pt + fwd * hl
	head.head = spec.add_bone("head", K.HEAD, pt, htip, prev, hr * 0.8, hr * 0.4)
	var hpts := PackedVector3Array()
	var hradii := PackedFloat32Array()
	var hbones := PackedInt32Array()
	for i: int in profile.size():
		var t: float = float(i) / float(profile.size() - 1)
		hpts.append(pt.lerp(htip, t) - fwd * hr * 0.25)
		hradii.append(hr * float(profile[i]))
		if i > 0:
			hbones.append(head.head)
	var skull: PMBodySpec.Prim = spec.add_tube(hpts, hradii, hbones, pl.skin.lightened(0.05), pl.skin.lerp(pl.dark, 0.4), 14, 3)
	skull.ellipse = ellipse
	var prof: Array = []
	for v: Variant in profile:
		prof.append(float(v) * hr)
	spec.bone_profile[head.head] = prof
	spec.bone_ellipse[head.head] = ellipse
	# Mâchoire(s).
	_add_jaws(pl, head, pt, htip, fwd, hr)
	spec.heads.append(head)
	return head


static func _add_jaws(pl: PMBodyPlanner, head: PMBodySpec.Head, hstart: Vector3, htip: Vector3, fwd: Vector3, hr: float) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var f: Basis = spec.bone_frame(head.head)
	if p.head_shape == HS.SPLIT:
		# Mandibles latérales qui s'écartent.
		for side: float in [-1.0, 1.0]:
			var hinge: Vector3 = hstart.lerp(htip, 0.45) + f.x * side * hr * 0.7 - f.z * hr * 0.2
			var tip: Vector3 = htip + fwd * hr * 0.6 + f.x * side * hr * 0.2 - f.z * hr * 0.2
			var jb: int = spec.add_bone("mandible", K.JAW, hinge, tip, head.head, hr * 0.25, hr * 0.08)
			var m: PMBodySpec.Prim = spec.add_tube(PackedVector3Array([hinge, hinge.lerp(tip, 0.5) + f.x * side * hr * 0.25, tip]),
					PackedFloat32Array([hr * 0.25, hr * 0.18, 0.0]), PackedInt32Array([jb, jb]), pl.dark, pl.claw, 8, 3, 0.0)
			m.cap_start = true
			head.jaws.append(jb)
			head.jaw_axes.append(f.z * side)
		return
	var hinge2: Vector3 = hstart.lerp(htip, 0.15) - f.z * hr * 0.45
	var jtip: Vector3 = hstart.lerp(htip, 0.95) - f.z * hr * 0.42
	var jaw_bone: int = spec.add_bone("jaw", K.JAW, hinge2, jtip, head.head, hr * 0.45, hr * 0.2)
	var jaw_r: float = hr * lerpf(0.32, 0.5, p.jaw)
	var jaw_tube: PMBodySpec.Prim = spec.add_tube(PackedVector3Array([hinge2, hinge2.lerp(jtip, 0.5), jtip]),
			PackedFloat32Array([jaw_r, jaw_r * 0.85, jaw_r * 0.45]), PackedInt32Array([jaw_bone, jaw_bone]),
			pl.gum.lerp(pl.dark, 0.5), pl.dark, 10, 3)
	jaw_tube.ellipse = Vector2(1.25, 0.55)
	# Intérieur de la bouche (sombre) ; les dents sont posées par la pièce jaw_teeth.
	spec.add_ellipsoid(head.head, hstart.lerp(htip, 0.55) - f.z * hr * 0.3,
			Basis(f.x * hr * 0.65, f.y * hl_half(hstart, htip), f.z * hr * 0.2), pl.gum.darkened(0.6))
	head.jaws.append(jaw_bone)
	head.jaw_axes.append(f.x)


static func hl_half(a: Vector3, b: Vector3) -> float:
	return a.distance_to(b) * 0.32


static func _add_eyes_on_head(pl: PMBodyPlanner, head: PMBodySpec.Head, count: int) -> void:
	var p: PMPhenotype = pl.p
	var b: int = head.head
	for i: int in count:
		var t: float = 0.7
		var theta: float = 0.0
		match p.eye_place:
			E.NORMAL:
				if count == 1:
					t = 0.78
					theta = 0.45
				else:
					var row: int = i / 2
					var side: float = -1.0 if i % 2 == 0 else 1.0
					if count % 2 == 1 and i == count - 1:
						side = 0.0
					t = 0.72 - float(row) * 0.12
					theta = side * (0.85 + float(row) * 0.22)
			E.CLUSTER:
				t = 0.78 + pl.rng.randf_range(-0.12, 0.08)
				theta = pl.rng.randf_range(-0.75, 0.75)
			E.SCATTERED:
				t = pl.rng.randf_range(0.2, 0.9)
				theta = pl.rng.randf_range(-2.2, 2.2)
			E.STALKS:
				continue  # pièce eye_stalk (pédoncule + globe)
		_add_eye(pl, b, t, theta, p.eye_size * pl.asym_factor())


static func _add_eyes_on_body(pl: PMBodyPlanner, count: int) -> void:
	var spec: PMBodySpec = pl.spec
	var targets: PackedInt32Array = spec.spine.duplicate()
	if pl.p.plan == PMGeneTable.Plan.COLONY:
		return  # les petits corps portent leurs propres yeux (PMPlannerExtras)
	for i: int in count:
		var b: int = targets[pl.rng.randi_range(0, targets.size() - 1)]
		var theta: float = pl.rng.randf_range(-1.9, 1.9)
		if pl.p.plan == PMGeneTable.Plan.BIPED or pl.p.plan == PMGeneTable.Plan.TRIPOD:
			theta += PI  # sur le torse, face au joueur
		_add_eye(pl, b, pl.rng.randf_range(0.2, 0.85), theta, pl.p.eye_size * pl.asym_factor() * 1.2)


## Œil posé sur la peau d'un os : orbite sombre + globe émissif.
static func _add_eye(pl: PMBodyPlanner, bone: int, t: float, theta: float, size: float) -> void:
	var sp: Array[Vector3] = pl.spec.surface_point(bone, t, theta, -0.08)
	eyeball(pl, bone, sp[0], sp[1], size)


static func eyeball(pl: PMBodyPlanner, bone: int, pos: Vector3, normal: Vector3, size: float) -> void:
	var f: Basis = PMBodySpec.frame_for(normal, Vector3.UP if absf(normal.y) < 0.9 else Vector3.BACK)
	var socket := Basis(f.x * size * 1.45, f.y * size * 0.6, f.z * size * 1.25)
	pl.spec.add_ellipsoid(bone, pos, socket, pl.dark.darkened(0.6))
	# Globe orienté : z local = direction du regard, x local = haut (iris et pupille du shader d'œil).
	var globe := Basis(f.z * size, f.x * size, f.y * size)
	pl.spec.add_ellipsoid(bone, pos + normal * size * 0.25, globe, Color.WHITE, 1)
	pl.eye_bones.append(bone)
	pl.eye_pos.append(pos)
	pl.eye_nrm.append(normal)
	pl.eye_sizes.append(size)
