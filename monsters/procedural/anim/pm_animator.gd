class_name PMAnimator
extends Node
## Animation procédurale d'un monstre : corps (balancement, respiration, inclinaison, onde du
## serpent), appuis (PMGait), membres, têtes, chaînes ; gestes (PMActions). Écrit les poses du
## Skeleton3D. Entrées posées par ProcMonster : velocity, look_target, excitement, frozen...

const P := PMGeneTable.Plan
const GA := PMGeneTable.Gait

var spec: PMBodySpec
var p: PMPhenotype
var skeleton: Skeleton3D
var pivot: Node3D

var gait := PMGait.new()
var actions := PMActions.new()
var deltas: Array[Transform3D] = []
var mouth_axes: PackedVector3Array = []
var first_arm: int = -1

# Entrées.
var velocity: Vector3 = Vector3.ZERO      ## vitesse monde du corps
var look_target: Vector3 = Vector3.ZERO   ## point monde regardé
var look_weight: float = 0.0
var excitement: float = 0.0               ## 0 calme .. 1 enragé
var curious: float = 0.0                  ## cou-périscope : envie de tendre le cou
var hide_face: float = 0.0                ## se cacher de la lumière
var speaking: float = 0.0                 ## voix en cours (bouches / mâchoire)
var jaw_base: float = 0.0
var frozen: bool = false

# État (lu par les modules de pose).
var time: float = 0.0
var walk_phase: float = 0.0
var speed: float = 0.0
var velocity_local: Vector3 = Vector3.ZERO
var look_local: Vector3 = Vector3.ZERO
var tremor_noise: float = 0.0
var body: Transform3D = Transform3D.IDENTITY
var anim_speed: float = 1.0

var _stop_motion_acc: float = 0.0
var _seed_f: float = 0.0


func setup(body_spec: PMBodySpec, phen: PMPhenotype, skel: Skeleton3D, pivot_node: Node3D) -> void:
	spec = body_spec
	p = phen
	skeleton = skel
	pivot = pivot_node
	gait.setup(spec, p)
	actions.setup(p)
	anim_speed = p.fx(&"anim_speed", 1.0)
	_seed_f = float(p.genome.seed_id % 1000) * 0.13
	deltas.resize(spec.bone_count())
	deltas.fill(Transform3D.IDENTITY)
	for mb: int in spec.mouths:
		var parent: int = spec.parents[mb]
		mouth_axes.append(PMBodySpec.frame_for(spec.bone_dir(mb), spec.bone_dir(parent)).x.normalized())
	for i: int in spec.limbs.size():
		if not spec.limbs[i].walking:
			first_arm = i
			break


## Point de la tête principale (ou du haut du corps), espace squelette.
func head_point() -> Vector3:
	if not spec.heads.is_empty():
		var hb: int = spec.heads[0].head
		return deltas[hb] * spec.heads_pos[hb].lerp(spec.tails_pos[hb], 0.5)
	var top: int = spec.spine[spec.spine.size() - 1]
	return deltas[top] * spec.tails_pos[top]


## Point monde de la tête (voix, regard des autres monstres).
func head_world() -> Vector3:
	return pivot.global_transform * head_point()


## Point monde du dos (là où s'assoit un passager).
func back_world() -> Vector3:
	var mid: int = spec.spine[spec.spine.size() / 2]
	var top: Vector3 = spec.heads_pos[mid].lerp(spec.tails_pos[mid], 0.5) + Vector3.UP * spec.radius_a[mid] * 0.9
	return pivot.global_transform * (deltas[mid] * top)


func _process(delta: float) -> void:
	if spec == null or frozen:
		return
	var dt: float = delta * anim_speed
	speed = velocity.length()
	actions.update(dt, speed < 0.15)
	gait.update(dt, pivot.global_transform, velocity, anim_speed * (1.0 + excitement * 0.5))
	time += dt
	walk_phase += dt * (speed / maxf(gait.stride, 0.2)) * PI
	var fps: float = p.fx(&"stop_motion", 0.0)
	if fps > 0.0:
		# Poses sautées gardées, mais jamais sous la cadence minimale (sinon on dirait un clignotement).
		fps = maxf(fps, PMLightTuning.shared().stop_motion_min_fps)
		_stop_motion_acc += delta
		if _stop_motion_acc < 1.0 / fps:
			return
		_stop_motion_acc = 0.0
	pose_now()


## Calcule et écrit la pose courante (aussi appelé une fois à la création).
func pose_now() -> void:
	var inv: Transform3D = pivot.global_transform.affine_inverse()
	velocity_local = inv.basis * velocity
	look_local = inv * look_target
	tremor_noise = PMPose.wobble(time * 9.0, _seed_f) * (p.tremor * 0.04 + excitement * 0.015)
	_body_pose()
	PMPoseLimbs.apply(self, inv)
	PMPoseHeads.apply(self)
	PMPoseChains.apply(self)
	for i: int in deltas.size():
		var d: Transform3D = deltas[i]
		skeleton.set_bone_pose(i, Transform3D(d.basis, d * spec.heads_pos[i]))


func _body_pose() -> void:
	var s: float = p.scale
	var act: PMActions = actions
	var joints: PackedVector3Array = []
	for b: int in spec.spine:
		joints.append(spec.heads_pos[b])
	joints.append(spec.tails_pos[spec.spine[spec.spine.size() - 1]])
	var pivot_pt: Vector3 = joints[0]
	var horizontal: bool = p.plan != P.BIPED and p.plan != P.TRIPOD and p.plan != P.FLOATER
	if horizontal:
		pivot_pt = (joints[0] + joints[joints.size() - 1]) * 0.5
	var moving: float = clampf(speed / maxf(p.speed, 0.3), 0.0, 1.5)
	# Hauteur : marche, bond, respiration, se tasse / se cabre.
	var y: float = sin(walk_phase * 2.0) * 0.025 * s * moving
	y += gait.hop_air * 0.7
	y += sin(time * p.breath_rate * TAU) * 0.01 * s * (1.0 + excitement * 2.0)
	y -= act.crouch * spec.hip_height * 0.28
	y += act.rear * 0.12 * s
	if p.plan == P.FLOATER:
		y += sin(time * 0.9 + _seed_f) * 0.1 * s
	if p.has_fx(&"melt"):
		y -= (0.5 + 0.5 * sin(time * 0.3)) * 0.04 * s
	# Inclinaison avant (positive = penché / museau bas), roulis, lacet.
	var pitch: float = moving * 0.08 + act.lunge * 0.35 - act.rear * 0.45 + act.sniff * 0.3 + act.crouch * 0.15
	if p.gait == GA.GALLOP:
		pitch += sin(walk_phase * 2.0) * 0.12 * moving
	if p.plan == P.FLOATER:
		pitch += clampf(velocity_local.z, -1.0, 1.0) * 0.25
	var roll: float = act.sway + sin(walk_phase) * 0.05 * p.sway * moving + tremor_noise
	roll += sin(time * 0.8 + _seed_f) * 0.03 * p.sway
	if p.has_fx(&"stilts"):
		roll += sin(time * 1.1) * 0.07 + sin(time * 2.7) * 0.03
	if p.gait == GA.STAGGER:
		roll += PMPose.wobble(time * 0.8, _seed_f) * 0.12
	if p.asym > 0.4:
		roll += (p.asym - 0.4) * 0.3  # penche du côté le plus lourd
	var yaw: float = act.tic_body * 0.25 * signf(sin(time * 13.0 + _seed_f))
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)
	var offset := Vector3(0.0, y, act.lunge * 0.35 * s)
	body = Transform3D(rot, pivot_pt + offset - rot * pivot_pt)
	# Onde latérale (serpent, mille-pattes, se tord) et torsion de la colonne.
	var wave_amp: float = 0.0
	if p.plan == P.SERPENT:
		wave_amp = 0.18 * s * (0.35 + moving)
	elif p.plan == P.CENTIPEDE or p.gait == GA.WRITHE:
		wave_amp = 0.06 * s * (0.3 + moving)
	var wave_phase: float = time * (1.5 + moving * 4.0)
	var n: int = joints.size()
	var posed := PackedVector3Array()
	for k: int in n:
		var pt: Vector3 = body * joints[k]
		if wave_amp > 0.0:
			var u: float = float(k) / float(maxi(n - 1, 1))
			var env: float = lerpf(1.0, 0.35, u) if p.plan == P.SERPENT else 1.0
			pt += body.basis * Vector3(sin(wave_phase - float(k) * 0.9) * wave_amp * env, 0.0, 0.0)
		posed.append(pt)
	if spec.spine.size() == 1:
		deltas[spec.spine[0]] = body
		return
	for k: int in spec.spine.size():
		var b: int = spec.spine[k]
		var ref: Basis = body.basis if k == 0 else deltas[spec.spine[k - 1]].basis
		deltas[b] = PMPose.seg_delta(spec, b, posed[k], posed[k + 1], ref)
