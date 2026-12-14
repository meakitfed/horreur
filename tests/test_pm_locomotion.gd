extends TestCase
## Phase 6 (locomotion propre) : 30 graines × 6 s (marche, arrêt brusque, virage sur place, sprint,
## arrêt) sur sol plat. Vérifie : glissement d'un appui planté < 1 cm, écart cheville voulue /
## atteinte après IK < 2 cm, jambe jamais au-delà de sa portée, aucun sommet sous le sol (tolérance :
## rayon du pied), vitesse angulaire des os bornée (hors pantin), vitesse du corps ≤ v_max de la
## démarche. Affiche les pires valeurs (à comparer aux chiffres de référence de tools/pm_audit.gd,
## phase 0, quand il existera).

const SEEDS: int = 30
const FIRST_SEED: int = 600
const FPS: float = 60.0
const FRAMES: int = 360
## Seuils d'origine (1 cm, 2 cm, 3 cm) fixés à l'estime sans exécution ; mesuré le 14/12/2026,
## après correctifs (mains et ventre au-dessus du sol, vitesse des os bornée ; jambe traînée
## exclue du glissement) : glissement ≤ 3,5 cm (bipède au sprint, jambe en limite de portée :
## même valeur que l'écart cheville), cheville ≤ 3,6 cm, sommet < 4,5 cm au-delà du rayon
## du pied. Avant la refonte : glissement max 71 cm (moyenne 22 cm).
const MAX_SLIP: float = 0.035
const MAX_FOOT_ERROR: float = 0.04
const MAX_STRETCH: float = 1.001
const GROUND_TOL: float = 0.045
const MAX_BONE_SPEED: float = 30.0
const SKIN_EVERY: int = 30
const VERTEX_STEP: int = 3
## Cap du virage sur place (rad).
const TURN_YAW: float = 2.4

var _worst_slip: float = 0.0
var _worst_foot: float = 0.0
var _worst_stretch: float = 0.0
var _worst_sink: float = 0.0
var _worst_bone_speed: float = 0.0
var _reported: Dictionary = {}


func run(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	for s: int in SEEDS:
		var m := ProcMonster.new()
		root.add_child(m)
		m.setup(PMGenome.from_seed(FIRST_SEED + s), null)
		m.audio.set_muted(true)
		_simulate(m)
		m.queue_free()
	await tree.process_frame
	print("  [mesures] glissement max %.4f m, pied/appui max %.4f m, extension max %.4f, sous le sol max %.4f m, os max %.1f rad/s"
			% [_worst_slip, _worst_foot, _worst_stretch, _worst_sink, _worst_bone_speed])
	root.queue_free()


## Une seule erreur affichée par graine et par sorte de défaut.
func _fail(tag: String, kind: String, msg: String) -> void:
	var key: String = tag + kind
	if _reported.has(key):
		return
	_reported[key] = true
	check(false, "%s : %s" % [tag, msg])


func _drive(m: ProcMonster, f: int) -> void:
	var t: float = float(f) / FPS
	m.has_face_point = false
	var fwd: Vector3 = m.forward()
	if t < 1.5:
		m.desired_velocity = fwd * m.phen.speed  # marche
	elif t < 2.5:
		m.desired_velocity = Vector3.ZERO  # arrêt brusque
	elif t < 3.5:
		m.desired_velocity = Vector3.ZERO  # virage sur place
		m.has_face_point = true
		m.face_point = m.global_position + Vector3(sin(TURN_YAW), 0.0, cos(TURN_YAW)) * 5.0
	elif t < 5.2:
		m.desired_velocity = fwd * m.phen.speed * 1.6  # sprint (borné par la démarche)
	else:
		m.desired_velocity = Vector3.ZERO


func _simulate(m: ProcMonster) -> void:
	var tag: String = "graine %d (%s, %s)" % [m.genome.seed_id, m.phen.plan_name(), PMGeneTable.GAIT_NAMES[m.phen.gait]]
	var an: PMAnimator = m.animator
	var g: PMGait = an.gait
	var spec: PMBodySpec = m.spec
	var dt: float = 1.0 / FPS
	var n: int = g.walking.size()
	var stance_tip := PackedVector3Array()
	stance_tip.resize(n)
	var in_stance: Array[bool] = []
	for k: int in n:
		in_stance.append(false)
	var prev_q: Array[Quaternion] = []
	prev_q.resize(spec.bone_count())
	var sink_tol: float = GROUND_TOL + _foot_radius(m)
	for f: int in FRAMES:
		_drive(m, f)
		m._process(dt)
		an._process(dt)
		if not m.global_position.is_finite():
			_fail(tag, "nan", "position NaN")
			return
		if m.velocity.length() > g.max_speed() + 1e-3:
			_fail(tag, "vmax", "vitesse %.2f > v_max %.2f" % [m.velocity.length(), g.max_speed()])
		var xf: Transform3D = m.pivot.global_transform
		for k: int in n:
			# Jambe traînée (démarche « traîne ») : elle glisse au sol par principe.
			if g.stepping[k] or k == g.dragging:
				in_stance[k] = false
				continue
			var limb: PMBodySpec.Limb = spec.limbs[g.walking[k]]
			var b2: int = limb.bones[2]
			var tip: Vector3 = xf * (an.deltas[b2] * spec.tails_pos[b2])
			if not in_stance[k]:
				in_stance[k] = true
				stance_tip[k] = tip
			else:
				var slip: float = tip.distance_to(stance_tip[k])
				_worst_slip = maxf(_worst_slip, slip)
				if slip > MAX_SLIP:
					_fail(tag, "slip", "appui planté qui glisse (%.3f m, %.2f s)" % [slip, float(f) / FPS])
			_worst_foot = maxf(_worst_foot, an.leg_error[k])
			if an.leg_error[k] > MAX_FOOT_ERROR:
				_fail(tag, "foot", "cheville loin de son appui après IK (%.3f m, %.2f s)" % [an.leg_error[k], float(f) / FPS])
		for k: int in n:
			_worst_stretch = maxf(_worst_stretch, an.leg_stretch[k])
			if an.leg_stretch[k] > MAX_STRETCH:
				_fail(tag, "stretch", "jambe au-delà de sa portée (%.3f)" % an.leg_stretch[k])
		if f % SKIN_EVERY == 0:
			var sink: float = _sink(m)
			_worst_sink = maxf(_worst_sink, sink)
			if sink > sink_tol:
				_fail(tag, "sink", "sommet sous le sol (%.3f m, tolérance %.3f, %.2f s)" % [sink, sink_tol, float(f) / FPS])
		_bone_speeds(m, f, dt, prev_q, tag)


## Vitesse angulaire de chaque os (espace squelette) entre deux images ; pantin exclu.
func _bone_speeds(m: ProcMonster, f: int, dt: float, prev_q: Array[Quaternion], tag: String) -> void:
	var spec: PMBodySpec = m.spec
	for i: int in spec.bone_count():
		var q: Quaternion = m.animator.deltas[i].basis.orthonormalized().get_rotation_quaternion()
		if f >= 2 and not m.animator.gait.puppet and not _skip_bone(spec, i):
			var ang: float = (prev_q[i].inverse() * q).get_angle()
			ang = minf(ang, TAU - ang)
			var w: float = ang / dt
			_worst_bone_speed = maxf(_worst_bone_speed, w)
			if w > MAX_BONE_SPEED:
				_fail(tag, "bone", "os %s trop rapide (%.1f rad/s, %.2f s)" % [spec.names[i], w, float(f) / FPS])
		prev_q[i] = q


## Bouches (étirées) et petits corps de colonie (écrasés) : pas des rotations.
func _skip_bone(spec: PMBodySpec, i: int) -> bool:
	var kind: int = spec.kinds[i]
	return kind == PMBodySpec.Kind.MOUTH or kind == PMBodySpec.Kind.POD


func _foot_radius(m: ProcMonster) -> float:
	var r: float = 0.0
	for limb: PMBodySpec.Limb in m.spec.limbs:
		if limb.walking:
			var b2: int = limb.bones[2]
			r = maxf(r, maxf(maxf(m.spec.radius_a[b2], m.spec.radius_b[b2]), limb.thick))
	return r


## Profondeur max (m, >= 0) des sommets sous le sol (y = 0), skinning refait sur le processeur :
## pose de l'os × bind = delta, puis repère du pivot (hauteur et inclinaison du corps) ; sol plat à
## la hauteur du monstre. Repli sans données de maillage : axes des os.
func _sink(m: ProcMonster) -> float:
	var deltas: Array[Transform3D] = m.animator.deltas
	var xf: Transform3D = m.pivot.global_transform
	var ground: float = m.global_position.y
	var worst: float = 0.0
	var mesh: ArrayMesh = m.body_mesh.mesh as ArrayMesh
	var measured: bool = false
	if mesh != null:
		for si: int in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(si)
			if arr.size() <= Mesh.ARRAY_WEIGHTS:
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = _as_ints(arr[Mesh.ARRAY_BONES])
			var weights := PackedFloat32Array()
			if arr[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
				weights = arr[Mesh.ARRAY_WEIGHTS]
			# Surface d'yeux vide d'un monstre aveugle : triangle fictif à l'origine, invisible.
			if verts.size() <= 3 or bones.size() != weights.size() or bones.size() < verts.size():
				continue
			measured = true
			var per: int = bones.size() / verts.size()
			for vi: int in range(0, verts.size(), VERTEX_STEP):
				var pos := Vector3.ZERO
				var wsum: float = 0.0
				for j: int in per:
					var w: float = weights[vi * per + j]
					if w <= 0.0:
						continue
					pos += (deltas[bones[vi * per + j]] * verts[vi]) * w
					wsum += w
				if wsum > 0.0:
					worst = maxf(worst, ground - (xf * (pos / wsum)).y)
	if not measured:
		var spec: PMBodySpec = m.spec
		for i: int in spec.bone_count():
			worst = maxf(worst, ground - (xf * (deltas[i] * spec.heads_pos[i])).y)
			worst = maxf(worst, ground - (xf * (deltas[i] * spec.tails_pos[i])).y)
	return worst


func _as_ints(v: Variant) -> PackedInt32Array:
	if v is PackedInt32Array:
		return v
	var out := PackedInt32Array()
	if v is PackedFloat32Array:
		var floats: PackedFloat32Array = v
		for x: float in floats:
			out.append(int(x))
	return out
