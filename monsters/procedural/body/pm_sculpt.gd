class_name PMSculpt
extends RefCounted
## Sculpt du corps soudé (phase 4) : détails anatomiques ajoutés au PMBodySpec sous forme de
## primitives SDF peu nombreuses et locales (boîtes AABB petites), appliqués seulement avec le
## constructeur SDF (PMBodyPlanner._finish) :
## - orbites creusées et arcades au-dessus des yeux ;
## - côtes et clavicules saillantes, colonne en relief (vertèbres) ;
## - ventre creux, plis de peau (sillons annulaires), plaies (soustraction douce) ;
## - bruit de déplacement à 2 échelles avec déformation du domaine (PMSdfField.displacement).
## Intensités par archétype (PMArchetype.sculpt), tailles et budget d'éléments : PMSculptTuning.
## Les reliefs fins sont « weld » (soudés même sous la taille de cellule) et bornés à min_cells.

const Prim := PMBodySpec.Prim
const K := PMBodySpec.Kind
const P := PMGeneTable.Plan

var pl: PMBodyPlanner
var spec: PMBodySpec
var p: PMPhenotype
var t: PMSculptTuning
var rng: RandomNumberGenerator
## Éléments SDF ajoutés (≤ t.elem_budget) et rayon minimal d'un relief (m).
var used: int = 0
var rmin: float = 0.01


static func apply(planner: PMBodyPlanner) -> void:
	var s := PMSculpt.new()
	s._run(planner)


func _run(planner: PMBodyPlanner) -> void:
	pl = planner
	spec = pl.spec
	p = pl.p
	t = PMSculptTuning.shared()
	rng = RandomNumberGenerator.new()
	rng.seed = hash("pm_sculpt:%d" % p.genome.seed_id)
	rmin = PMSdfField._cell_size(spec, PMMeshTuning.shared()) * t.min_cells
	# Ordre = priorité dans le budget d'éléments.
	_orbits(_level(&"orbits"))
	_brows(_level(&"brow"))
	_ribs(_level(&"ribs") * (1.0 - p.fat))
	_spine_ridge(_level(&"spine_ridge") * (1.0 - 0.7 * p.fat))
	_clavicles(_level(&"clavicles") * (1.0 - p.fat))
	_belly(_level(&"belly_hollow"))
	_wounds(_level(&"wounds"))
	_folds(_level(&"folds"))
	_noise(_level(&"noise"))


func _level(op: StringName) -> float:
	return t.level(p.archetype, op)


## Réserve n éléments dans le budget.
func _room(n: int) -> bool:
	if used + n > t.elem_budget:
		return false
	used += n
	return true


## Os de colonne et position locale pour une position globale g (0 = bassin / queue, 1 = cou).
func _spine_at(g: float) -> Vector2:
	var n: int = spec.spine.size()
	var x: float = clampf(g, 0.0, 0.999) * float(n)
	var i: int = mini(int(x), n - 1)
	return Vector2(float(spec.spine[i]), x - float(i))


func _has_trunk() -> bool:
	return not spec.spine.is_empty() and p.plan != P.COLONY and p.plan != P.FLOATER


## Relief soudé (union) : tube à 1 sous-segment par segment.
func _ridge(pts: PackedVector3Array, radii: PackedFloat32Array, bones: PackedInt32Array, col: Color, blend: float) -> void:
	var pr: Prim = spec.add_tube(pts, radii, bones, col, col, 8, 2)
	pr.weld = true
	pr.subdivisions = 1
	pr.blend = blend


## Creux (soustraction douce) en ellipsoïde.
func _hollow(bone: int, center: Vector3, axes: Basis, blend: float) -> void:
	var pr: Prim = spec.add_ellipsoid(bone, center, axes, pl.dark)
	pr.op = Prim.Op.SUBTRACT
	pr.blend = blend


# --------------------------------------------------------------------------- tête

func _orbits(lvl: float) -> void:
	if lvl <= 0.0:
		return
	var n: int = 0
	for i: int in pl.eye_bones.size():
		if n >= t.max_orbits:
			return
		var b: int = pl.eye_bones[i]
		if spec.kinds[b] == K.STALK or spec.kinds[b] == K.POD:
			continue
		if not _room(1):
			return
		var s: float = pl.eye_sizes[i]
		var nrm: Vector3 = pl.eye_nrm[i]
		var f: Basis = PMBodySpec.frame_for(nrm)
		var r: float = maxf(s * t.orbit_radius, rmin)
		var depth: float = maxf(s * t.orbit_depth * (0.5 + 0.7 * lvl), rmin)
		_hollow(b, pl.eye_pos[i] + nrm * s * 0.3, Basis(f.x * r, f.y * depth, f.z * r), r * 0.35)
		n += 1


func _brows(lvl: float) -> void:
	if lvl <= 0.0:
		return
	var n: int = 0
	for i: int in pl.eye_bones.size():
		var b: int = pl.eye_bones[i]
		if spec.kinds[b] != K.HEAD:
			continue
		if n >= t.max_brows or not _room(1):
			return
		var s: float = pl.eye_sizes[i]
		var nrm: Vector3 = pl.eye_nrm[i]
		# « Haut » du crâne dans le plan tangent : l'arcade passe au-dessus de l'œil.
		var up_dir: Vector3 = PMPart.perp(nrm, spec.bone_frame(b).z)
		var across: Vector3 = nrm.cross(up_dir).normalized()
		var thick: float = maxf(s * t.brow_thickness * (0.6 + 0.4 * lvl), rmin)
		var c: Vector3 = pl.eye_pos[i] + up_dir * s * 1.2 + nrm * s * 0.25
		var axes := Basis(across * maxf(s * t.brow_length * 0.6, rmin), up_dir * thick, nrm * thick * 0.9)
		var pr: Prim = spec.add_ellipsoid(b, c, axes, pl.skin.lerp(pl.dark, 0.1))
		pr.weld = true
		pr.blend = s * 0.5
		n += 1


# --------------------------------------------------------------------------- tronc

func _ribs(lvl: float) -> void:
	if lvl <= 0.05 or not _has_trunk() or p.plan == P.ARACHNID or p.plan == P.SERPENT:
		return
	var pairs: int = clampi(int(round(float(t.max_rib_pairs) * (0.5 + 0.5 * lvl))), 1, t.max_rib_pairs)
	var r: float = maxf(p.girth * t.rib_radius * (0.6 + 0.4 * lvl), rmin)
	var col: Color = pl.skin.lightened(0.06)
	for k: int in pairs:
		var g: float = lerpf(1.0 - t.rib_zone, 0.92, (float(k) + 0.5) / float(pairs))
		var at: Vector2 = _spine_at(g)
		var b: int = int(at.x)
		for side: float in [-1.0, 1.0]:
			if not _room(2):
				return
			var pts := PackedVector3Array()
			var radii := PackedFloat32Array()
			var thetas: Array[float] = [0.55, 1.5, 2.45]
			for j: int in thetas.size():
				# La côte descend vers l'avant (vers le bas de l'os pour un tronc dressé).
				var tb: float = clampf(at.y - 0.06 * float(j), 0.0, 1.0)
				pts.append(spec.surface_point(b, tb, side * thetas[j], -0.02)[0])
				radii.append(r * (1.0 if j == 1 else 0.8))
			_ridge(pts, radii, PackedInt32Array([b, b]), col, r * 0.9)


func _spine_ridge(lvl: float) -> void:
	if lvl <= 0.05 or not _has_trunk() or p.plan == P.ARACHNID:
		return
	var n: int = clampi(int(round(float(t.max_vertebrae) * (0.5 + 0.5 * lvl))), 3, maxi(t.max_vertebrae, 3))
	if not _room(n - 1):
		return
	var rv: float = maxf(p.girth * t.vertebra_radius * (0.5 + 0.5 * lvl), rmin)
	var pts := PackedVector3Array()
	var radii := PackedFloat32Array()
	var bones := PackedInt32Array()
	for k: int in n:
		var at: Vector2 = _spine_at(lerpf(0.05, 0.95, float(k) / float(n - 1)))
		var b: int = int(at.x)
		var rb: float = maxf(lerpf(spec.radius_a[b], spec.radius_b[b], at.y), 1e-3)
		pts.append(spec.surface_point(b, at.y, 0.0, -0.4 * rv / rb)[0])
		radii.append(rv if k % 2 == 0 else rv * 0.6)  # vertèbre, puis creux entre deux
		if k > 0:
			bones.append(b)
	_ridge(pts, radii, bones, pl.skin.lightened(0.04), rv * 0.8)


func _clavicles(lvl: float) -> void:
	if lvl <= 0.05 or not (p.plan == P.BIPED or p.plan == P.TRIPOD or p.plan == P.CRAWLER):
		return
	var r: float = maxf(p.girth * t.clavicle_radius * (0.6 + 0.4 * lvl), rmin)
	var done: int = 0
	for limb: PMBodySpec.Limb in spec.limbs:
		if limb.anchor != pl.chest_bone or limb.side == 0.0 or done >= 2:
			continue
		if not _room(2):
			return
		var c: int = pl.chest_bone
		var sternum: Vector3 = spec.surface_point(c, 0.85, PI - limb.side * 0.25, -0.05)[0]
		var mid: Vector3 = spec.surface_point(c, 0.9, limb.side * 1.9, -0.02)[0]
		var root: Vector3 = spec.heads_pos[limb.bones[0]]
		_ridge(PackedVector3Array([sternum, mid, root]), PackedFloat32Array([r * 0.8, r, r * 0.9]),
				PackedInt32Array([c, c]), pl.skin.lightened(0.05), r * 0.9)
		done += 1


func _belly(lvl: float) -> void:
	if lvl <= 0.05 or p.fat >= 0.3 or not _has_trunk() or p.plan == P.SERPENT or p.plan == P.ARACHNID:
		return
	if not _room(1):
		return
	var upright: bool = p.plan == P.BIPED or p.plan == P.TRIPOD
	var at: Vector2 = _spine_at(0.35 if upright else 0.45)
	var b: int = int(at.x)
	var r: float = maxf(lerpf(spec.radius_a[b], spec.radius_b[b], at.y), 0.02)
	var rb: float = r * t.belly_radius
	# Centre hors de la peau : seule une calotte de profondeur ≈ 0,25 r × lvl est creusée.
	var sp: Array[Vector3] = spec.surface_point(b, at.y, PI, t.belly_radius - 0.25 * lvl)
	var f: Basis = PMBodySpec.frame_for(sp[1], spec.bone_dir(b))
	_hollow(b, sp[0], Basis(f.x * rb, f.y * rb, f.z * rb * 1.4), r * 0.3)


func _wounds(lvl: float) -> void:
	var count: int = int(round(float(t.max_wounds) * lvl))
	if count <= 0 or not _has_trunk():
		return
	for i: int in count:
		if not _room(1):
			return
		var b: int = spec.spine[rng.randi_range(0, spec.spine.size() - 1)]
		var sp: Array[Vector3] = spec.surface_point(b, rng.randf_range(0.2, 0.8), rng.randf_range(-PI, PI), 0.0)
		var nrm: Vector3 = sp[1]
		var along: Vector3 = PMPart.perp(nrm, Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)))
		var side: Vector3 = nrm.cross(along).normalized()
		var wl: float = maxf(p.girth * t.wound_length * 0.5 * rng.randf_range(0.6, 1.2), rmin * 2.0)
		var w: float = maxf(wl * 0.18, rmin)
		_hollow(b, sp[0], Basis(along * wl, nrm * maxf(wl * 0.25, rmin), side * w), w * 0.5)


func _folds(lvl: float) -> void:
	var count: int = int(round(float(t.max_folds) * lvl))
	if count <= 0 or spec.spine.is_empty() or p.plan == P.COLONY:
		return
	var rings: Array[Vector2] = []
	# Pli du cou (sous la tête), puis plis répartis sur le tronc (anneaux du ver).
	if not spec.heads.is_empty() and not spec.heads[0].neck.is_empty():
		rings.append(Vector2(float(spec.heads[0].neck[0]), 0.2))
	for k: int in count:
		rings.append(_spine_at(lerpf(0.3, 0.9, (float(k) + 0.5) / float(count))))
	var n: int = 0
	for ring: Vector2 in rings:
		if n >= count or not _room(6):
			return
		var b: int = int(ring.x)
		var rb: float = maxf(lerpf(spec.radius_a[b], spec.radius_b[b], ring.y), 1e-3)
		var fr: float = maxf(p.girth * t.fold_radius, rmin)
		var pts := PackedVector3Array()
		var radii := PackedFloat32Array()
		var bones := PackedInt32Array()
		for j: int in 7:
			var theta: float = TAU * float(j) / 6.0
			pts.append(spec.surface_point(b, ring.y, theta, 0.3 * fr / rb)[0])
			radii.append(fr)
			if j > 0:
				bones.append(b)
		var pr: Prim = spec.add_tube(pts, radii, bones, pl.dark, pl.dark, 6, 2)
		pr.op = Prim.Op.SUBTRACT
		pr.subdivisions = 1
		pr.blend = fr * 0.6
		n += 1


# --------------------------------------------------------------------------- bruit

func _noise(lvl: float) -> void:
	if lvl <= 0.0:
		return
	var sc: float = maxf(p.scale, 0.2)
	var f1: float = TAU / maxf(t.noise_wavelength_large * sc, 0.01)
	var f2: float = TAU / maxf(t.noise_wavelength_fine * sc, 0.005)
	var a1: float = t.noise_amp_large * sc * lvl
	var a2: float = t.noise_amp_fine * sc * lvl
	var w: float = t.noise_warp
	# Pente ajoutée (borne) : gyroïde normalisée de gradient ≤ 2,31, fréquences effectives
	# augmentées par la déformation du domaine (cf. PMSdfField.displacement).
	var slope: float = a1 * 2.31 * f1 * (1.0 + 0.5 * w) + a2 * 2.31 * (f2 + 0.25 * f1 * w)
	if slope > t.noise_slope_max:
		var k: float = t.noise_slope_max / slope
		a1 *= k
		a2 *= k
	spec.noise_amp = Vector2(a1, a2)
	spec.noise_freq = Vector2(f1, f2)
	spec.noise_warp = w
	spec.noise_offset = Vector3(rng.randf_range(-100.0, 100.0), rng.randf_range(-100.0, 100.0), rng.randf_range(-100.0, 100.0))
