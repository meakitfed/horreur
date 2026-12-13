class_name PMBodyPlanner
extends RefCounted
## Phénotype -> PMBodySpec (corps au repos). Construit la colonne selon le plan de corps, puis
## délègue membres (PMPlannerLimbs), têtes (PMPlannerHeads) et ajouts (PMPlannerExtras), puis
## les pièces de détail (PMPartRegistry, phase 4) et le sculpt du corps soudé (PMSculpt).
## Pieds au sol par construction : la hauteur des hanches découle de la portée des jambes.

const P := PMGeneTable.Plan

var p: PMPhenotype
var spec: PMBodySpec
var rng: RandomNumberGenerator

# Couleurs partagées par les sous-planificateurs.
var skin: Color
var dark: Color
var gum: Color = Color(0.36, 0.12, 0.12)
var tooth: Color = Color(0.78, 0.72, 0.56)
var claw: Color = Color(0.05, 0.045, 0.045)
var horn: Color

# Repères posés par la colonne, lus par les sous-planificateurs.
var hip_bone: int = -1          ## os qui porte les jambes arrière / le bassin
var chest_bone: int = -1        ## os qui porte les épaules et le cou
var neck_base: Vector3
var neck_dir: Vector3 = Vector3.UP
var tail_base: Vector3
var tail_dir: Vector3 = Vector3.BACK
var joints: PackedVector3Array = []   ## articulations de la colonne (n + 1 points)
var spine_radii: PackedFloat32Array = []
var hover: float = 0.0          ## flottant : hauteur du bas du corps
## Yeux posés (PMPlannerHeads.eyeball) : os, centre, normale, taille. Lus par le sculpt (orbites).
var eye_bones := PackedInt32Array()
var eye_pos := PackedVector3Array()
var eye_nrm := PackedVector3Array()
var eye_sizes := PackedFloat32Array()


static func build(phen: PMPhenotype) -> PMBodySpec:
	var planner := PMBodyPlanner.new()
	planner._base(phen)
	planner._finish()
	return planner.spec


## Planificateur arrêté avant les pièces de détail et le sculpt (tests des pièces).
static func build_base(phen: PMPhenotype) -> PMBodyPlanner:
	var planner := PMBodyPlanner.new()
	planner._base(phen)
	return planner


func _base(phen: PMPhenotype) -> void:
	p = phen
	spec = PMBodySpec.new()
	rng = RandomNumberGenerator.new()
	rng.seed = hash("pm_body:%d" % p.genome.seed_id)
	skin = p.skin_color
	dark = p.skin_dark
	horn = Color(0.82, 0.78, 0.68) if p.skin_type != PMGeneTable.SkinKind.ASH else Color(0.1, 0.1, 0.1)
	if p.skin_type == PMGeneTable.SkinKind.BARK:
		horn = dark.darkened(0.3)
	_build_spine()
	PMPlannerLimbs.add_all(self)
	PMPlannerHeads.add_all(self)
	PMPlannerExtras.add_all(self)
	spec.compute_bounds()
	spec.body_bounds = spec.bounds


## Pièces de détail, sculpt (corps soudé seulement), sol, bornes.
func _finish() -> void:
	PMPartRegistry.build_all(self)
	if PMMeshTuning.shared().use_sdf():
		PMSculpt.apply(self)
	_lift_above_ground()
	spec.compute_bounds()


## Les ellipsoïdes (bedaine, tumeurs, bouches, yeux) ne traversent pas le sol.
## Les creux sculptés (soustractions) restent où ils sont.
func _lift_above_ground() -> void:
	for pr: PMBodySpec.Prim in spec.prims:
		if pr.type != PMBodySpec.Prim.Type.ELLIPSOID or pr.op == PMBodySpec.Prim.Op.SUBTRACT:
			continue
		var extent: float = Vector3(pr.axes.x.y, pr.axes.y.y, pr.axes.z.y).length()
		if pr.points[0].y < extent:
			pr.points[0].y = extent


## Variation asymétrique d'une grandeur (1 ± asym).
func asym_factor() -> float:
	return 1.0 + (rng.randf() - 0.5) * 0.5 * p.asym


func leg_reach() -> float:
	return p.leg_len


# --------------------------------------------------------------------------- colonne

func _build_spine() -> void:
	var n: int = p.spine_segs
	var length: float = p.spine_len
	var r: float = p.girth
	var reach: float = leg_reach()
	joints = PackedVector3Array()
	spine_radii = PackedFloat32Array()
	match p.plan:
		P.BIPED, P.TRIPOD:
			var foot_h: float = reach * 0.22 * 0.35
			spec.hip_height = reach * 0.93 + foot_h
			var pt := Vector3(0.0, spec.hip_height, 0.0)
			joints.append(pt)
			for k: int in n:
				var a: float = p.hunch * 1.05 * float(k + 1) / float(n)
				pt += Vector3(0.0, cos(a), sin(a)) * length / float(n)
				joints.append(pt)
			for k: int in n + 1:
				var t: float = float(k) / float(n)
				spine_radii.append(r * _profile(t, [0.85, 0.75 + 0.55 * p.fat, 1.0, 0.62]))
			neck_dir = Vector3(0.0, cos(p.hunch * 1.3), sin(p.hunch * 1.3) + 0.25).normalized()
			tail_dir = Vector3(0.0, -0.4, -1.0).normalized()
		P.QUADRUPED, P.HEXAPOD, P.CENTIPEDE:
			var factor: float = 0.88 if p.plan == P.QUADRUPED else 0.5
			spec.hip_height = reach * factor + (reach * 0.08 if p.plan == P.QUADRUPED else reach * 0.2)
			for k: int in n + 1:
				var t: float = float(k) / float(n)
				var arc: float = sin(PI * t) * p.hunch * 0.18 * length / maxf(1.0, float(n) * 0.3)
				joints.append(Vector3(0.0, spec.hip_height + arc + t * 0.06 * length, -length * 0.5 + t * length))
				spine_radii.append(r * _profile(t, [0.9, 1.0 + 0.5 * p.fat, 0.95, 0.65]))
			neck_dir = Vector3(0.0, 0.55, 0.85).normalized()
			tail_dir = Vector3(0.0, 0.1, -1.0).normalized()
		P.ARACHNID:
			spec.hip_height = reach * 0.45 + reach * 0.18
			n = 3
			for k: int in n + 1:
				var t: float = float(k) / float(n)
				joints.append(Vector3(0.0, spec.hip_height + (1.0 - t) * 0.25 * length, -length * 0.7 + t * length))
				spine_radii.append(r * _profile(t, [0.7, 1.5 + 0.6 * p.fat, 0.85, 0.6]))
			neck_dir = Vector3(0.0, 0.15, 1.0).normalized()
			tail_dir = Vector3(0.0, -0.3, -1.0).normalized()
		P.CRAWLER:
			var chest_h: float = p.arm_len * 0.72
			spec.hip_height = chest_h
			for k: int in n + 1:
				var t: float = float(k) / float(n)
				var y: float = lerpf(r * 0.85, chest_h, pow(t, 1.6))
				joints.append(Vector3(0.0, y, lerpf(-length * 0.85, length * 0.15, t)))
				spine_radii.append(r * _profile(t, [0.85, 0.8 + 0.5 * p.fat, 1.05, 0.65]))
			neck_dir = Vector3(0.0, 0.45, 0.9).normalized()
			tail_dir = Vector3(0.0, -0.1, -1.0).normalized()
		P.SERPENT:
			spec.hip_height = r
			for k: int in n + 1:
				var t: float = float(k) / float(n)
				var rise: float = smoothstep(0.7, 1.0, t) * (0.3 + 0.7 * p.hunch) * 0.55 * p.scale
				joints.append(Vector3(0.0, r * 0.95 + rise, -length * 0.5 + t * length))
				spine_radii.append(r * (0.18 + 0.82 * smoothstep(0.0, 0.45, t)) * (1.0 + 0.4 * p.fat * sin(PI * t)))
			neck_dir = Vector3(0.0, 0.25, 1.0).normalized()
		P.FLOATER:
			var dangle: float = maxf(p.arm_len * 1.05, p.tentacles * 0.0 + p.scale * 0.6)
			hover = maxf(dangle + 0.25, 0.9 * p.scale)
			spec.hip_height = hover
			for k: int in n + 1:
				var t: float = float(k) / float(n)
				joints.append(Vector3(0.0, hover + t * length, sin(PI * t) * 0.1 * length))
				spine_radii.append(r * _profile(t, [0.5, 1.3 + 0.6 * p.fat, 1.1, 0.6]))
			neck_dir = Vector3(0.0, 0.5, 0.85).normalized()
			tail_dir = Vector3.DOWN
		P.COLONY:
			spec.hip_height = r * 0.8
			n = 1
			joints.append(Vector3(0.0, r * 0.5, 0.0))
			joints.append(Vector3(0.0, r * 1.2, 0.0))
			spine_radii.append(r * 0.6)
			spine_radii.append(r * 0.4)
	# Le ventre ne passe jamais sous le sol.
	for k: int in joints.size():
		joints[k].y = maxf(joints[k].y, spine_radii[k] * 0.95)
	for k: int in joints.size() - 1:
		var bone: int = spec.add_bone("spine", PMBodySpec.Kind.SPINE, joints[k], joints[k + 1],
				spec.spine[k - 1] if k > 0 else -1, spine_radii[k], spine_radii[k + 1])
		spec.spine.append(bone)
	hip_bone = spec.spine[0]
	chest_bone = spec.spine[spec.spine.size() - 1]
	neck_base = joints[joints.size() - 1]
	tail_base = joints[0]
	if p.plan == P.COLONY:
		spec.add_ellipsoid(hip_bone, joints[0] + Vector3.UP * r * 0.3, Basis.from_scale(Vector3(r, r * 0.7, r)), dark.lerp(skin, 0.4))
		return
	var bones := PackedInt32Array()
	for b: int in spec.spine:
		bones.append(b)
	var body: PMBodySpec.Prim = spec.add_tube(joints, spine_radii, bones, dark.lerp(skin, 0.75), skin, 16, 5)
	body.ellipse = Vector2(1.2, 0.9) if p.plan == P.BIPED or p.plan == P.TRIPOD else Vector2(1.05, 0.9)
	body.up = Vector3.BACK if p.plan == P.BIPED or p.plan == P.TRIPOD or p.plan == P.FLOATER else Vector3.UP
	for b: int in spec.spine:
		spec.bone_ellipse[b] = body.ellipse
	# Bedaine pendante des obèses.
	if p.fat > 0.3 and p.plan != P.SERPENT:
		var mid: int = spec.spine[spec.spine.size() / 2]
		var c: Vector3 = spec.heads_pos[mid].lerp(spec.tails_pos[mid], 0.3)
		var belly_dir: Vector3 = Vector3.FORWARD * -1.0 if p.plan == P.BIPED or p.plan == P.TRIPOD else Vector3.DOWN
		var br: float = r * (0.8 + p.fat * 0.6)
		spec.add_ellipsoid(mid, c + belly_dir * r * 0.45, Basis.from_scale(Vector3(br * 1.1, br, br)), skin.lerp(dark, 0.15))
	# Abdomen d'araignée.
	if p.plan == P.ARACHNID:
		var ab: float = r * (1.6 + p.fat)
		spec.add_ellipsoid(hip_bone, joints[0] + Vector3(0.0, ab * 0.3, -ab * 0.6),
				Basis.from_scale(Vector3(ab * 0.9, ab * 0.8, ab * 1.15)), skin.lerp(dark, 0.3))


## Profil de rayon le long de la colonne : valeurs régulièrement réparties de t = 0 à 1.
static func _profile(t: float, values: Array) -> float:
	var f: float = clampf(t, 0.0, 1.0) * float(values.size() - 1)
	var i: int = mini(int(f), values.size() - 2)
	return lerpf(float(values[i]), float(values[i + 1]), f - float(i))
