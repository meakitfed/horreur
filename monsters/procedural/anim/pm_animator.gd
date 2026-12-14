class_name PMAnimator
extends Node
## Animation procédurale d'un monstre : corps (hauteur et pente des appuis réels, rebond aux posés,
## couche de vie, onde du serpent), appuis (PMGait), membres, têtes, chaînes ; gestes (PMActions).
## Écrit les poses du Skeleton3D. Entrées posées par ProcMonster : velocity, look_target,
## excitement, frozen... Réglages : PMGaitTuning (tuning/pm_gait_tuning.tres).

const P := PMGeneTable.Plan
const GA := PMGeneTable.Gait
## Clé du ressort de hauteur / pente des appuis (les autres clés sont des index d'os).
const SPRING_SUPPORT: int = -1

var spec: PMBodySpec
var p: PMPhenotype
var skeleton: Skeleton3D
var pivot: Node3D
var tuning: PMGaitTuning

var gait := PMGait.new()
var actions := PMActions.new()
## Ressorts amortis (tête, cou, queue, tentacules, mâchoire, appuis) : suivent avec retard.
var springs := PMSpring.Bank.new()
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
var walk_phase: float = 0.0               ## cycle de pas en radians (gait.cycle × TAU)
var speed: float = 0.0
var velocity_local: Vector3 = Vector3.ZERO
var look_local: Vector3 = Vector3.ZERO
var tremor_noise: float = 0.0             ## pantin seulement (0 sinon)
var body: Transform3D = Transform3D.IDENTITY
var anim_speed: float = 1.0
## Temps d'animation écoulé depuis la dernière pose complète (pas des ressorts).
var pose_dt: float = 0.0
## Base monde du pivot (et inverse) à la pose courante : les ressorts travaillent en espace monde.
var pivot_basis: Basis = Basis.IDENTITY
var pivot_inv_basis: Basis = Basis.IDENTITY
## Couche de vie unique : micro-mouvements lents (x, z en rad) et respiration (-1..1).
var life: Vector3 = Vector3.ZERO
var life_breath: float = 0.0
## Mesures de la dernière pose, par membre porteur : écart cheville voulue / atteinte (m) et
## distance hanche-cheville / portée (tests de locomotion).
var leg_error: PackedFloat32Array = []
var leg_stretch: PackedFloat32Array = []
## Par os, géométrie de repos (PMPoseLimbs.measure_geometry) : profondeur sous la tête de l'os
## et rayon maximal. Mains et chaînes restent au-dessus du sol.
var bone_below: PackedFloat32Array = []
var bone_thick: PackedFloat32Array = []
## Réglages de démarche de l'archétype (PMArchetype.gait_tuning, 0 si absent), lus une fois.
var arch_bounce: float = 0.0

var _arch_stillness: float = 0.0
var _arch_weight: float = 0.0
var _arch_lean: float = 0.0
var _arch_sway: float = 0.0
var _arch_crouch: float = 0.0
var _arch_lunge: float = 0.0
var _arch_wave: float = 0.0

var _stop_motion_acc: float = 0.0
var _seed_f: float = 0.0
var _bob: float = 0.0
var _bob_v: float = 0.0
var _drop: float = 0.0
## Rotation de chaque os à l'image précédente (anti-saccade, _limit_bone_speed).
var _prev_rot: Array[Quaternion] = []
## Vitesse angulaire maximale d'un os (rad/s) hors pantin : au-delà, l'os rattrape sur plusieurs
## images (une IK qui bascule de côté ne fait plus claquer le membre en une image).
const MAX_BONE_SPEED: float = 28.0


func setup(body_spec: PMBodySpec, phen: PMPhenotype, skel: Skeleton3D, pivot_node: Node3D) -> void:
	spec = body_spec
	p = phen
	skeleton = skel
	pivot = pivot_node
	tuning = PMGaitTuning.shared()
	gait.setup(spec, p, tuning)
	gait.footfall.connect(_on_gait_footfall)
	actions.setup(p)
	_arch_stillness = clampf(PMGaitTuning.arch_value(p, &"stillness"), 0.0, 1.0)
	_arch_weight = PMGaitTuning.arch_value(p, &"weight")
	_arch_lean = PMGaitTuning.arch_value(p, &"lean")
	_arch_sway = PMGaitTuning.arch_value(p, &"sway")
	_arch_crouch = PMGaitTuning.arch_value(p, &"crouch")
	_arch_lunge = PMGaitTuning.arch_value(p, &"lunge")
	_arch_wave = PMGaitTuning.arch_value(p, &"wave")
	arch_bounce = PMGaitTuning.arch_value(p, &"bounce")
	anim_speed = p.fx(&"anim_speed", 1.0)
	_seed_f = float(p.genome.seed_id % 1000) * 0.13
	deltas.resize(spec.bone_count())
	deltas.fill(Transform3D.IDENTITY)
	leg_error.resize(gait.walking.size())
	leg_stretch.resize(gait.walking.size())
	PMPoseLimbs.measure_geometry(self)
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
	# Les pas suivent le temps réel (le corps avance en temps réel) : pas de glissement si la
	# vitesse d'animation n'est pas 1.
	gait.update(delta, pivot.global_transform, velocity, anim_speed * (1.0 + excitement * 0.5))
	time += dt
	walk_phase = gait.cycle * TAU
	pose_dt += dt
	var bob: Vector2 = PMSpring.damp(_bob, _bob_v, 0.0, tuning.bob_omega, delta)
	_bob = bob.x
	_bob_v = bob.y
	var fps: float = p.fx(&"stop_motion", 0.0)
	if fps > 0.0:
		# Poses sautées gardées, mais jamais sous la cadence minimale (sinon on dirait un clignotement).
		fps = maxf(fps, PMLightTuning.shared().stop_motion_min_fps)
		_stop_motion_acc += delta
		if _stop_motion_acc < 1.0 / fps:
			pose_legs()  # pantin : le haut est figé, les pieds restent plantés
			return
		_stop_motion_acc = 0.0
	pose_now()


## Calcule et écrit la pose courante (aussi appelé une fois à la création).
func pose_now() -> void:
	var gt: Transform3D = pivot.global_transform
	var inv: Transform3D = gt.affine_inverse()
	pivot_basis = gt.basis.orthonormalized()
	pivot_inv_basis = pivot_basis.inverse()
	velocity_local = inv.basis * velocity
	look_local = inv * look_target
	_update_life()
	_body_pose(inv)
	_lower_pelvis(inv)
	PMPoseLimbs.apply(self, inv)
	PMPoseHeads.apply(self)
	PMPoseChains.apply(self)
	_limit_bone_speed()
	_write_bones()
	pose_dt = 0.0


## Jambes seules, sur la colonne de la dernière pose complète (pantin en stop motion).
func pose_legs() -> void:
	PMPoseLimbs.apply_legs(self, pivot.global_transform.affine_inverse())
	_write_bones()


func _limit_bone_speed() -> void:
	var n: int = deltas.size()
	var first: bool = _prev_rot.size() != n
	if first:
		_prev_rot.resize(n)
	var max_step: float = MAX_BONE_SPEED * pose_dt
	for i: int in n:
		var d: Transform3D = deltas[i]
		var sc: Vector3 = d.basis.get_scale()
		if absf(sc.x - 1.0) > 0.01 or absf(sc.y - 1.0) > 0.01 or absf(sc.z - 1.0) > 0.01:
			_prev_rot[i] = Quaternion.IDENTITY if first else _prev_rot[i]
			continue  # os étiré ou écrasé (bouche, cou qui s'allonge, petit corps) : laissé tel quel
		var q: Quaternion = d.basis.get_rotation_quaternion()
		if not first and pose_dt > 0.0 and not gait.puppet:
			var prev: Quaternion = _prev_rot[i]
			var ang: float = prev.angle_to(q)
			if ang > max_step and ang > 1e-5:
				q = prev.slerp(q, max_step / ang)
				var head: Vector3 = d * spec.heads_pos[i]
				var b := Basis(q)
				deltas[i] = Transform3D(b, head - b * spec.heads_pos[i])
		_prev_rot[i] = q


func _write_bones() -> void:
	for i: int in deltas.size():
		var d: Transform3D = deltas[i]
		skeleton.set_bone_pose(i, Transform3D(d.basis, d * spec.heads_pos[i]))


## Corps retourné, téléporté : les ressorts se recalent au lieu de traverser l'écart.
func reset_springs() -> void:
	springs.reset()
	gait.initialized = false
	_prev_rot.clear()


## Une seule couche de « vie » au repos : respiration + micro-mouvements lents (amplitude
## réglée par PMGaitTuning, augmentée par le gène de tremblement). Pas d'empilement de bruits.
func _update_life() -> void:
	life_breath = sin(time * p.breath_rate * TAU)
	var amp: float = tuning.life_amp * (1.0 + p.tremor * tuning.life_tremor_gain) * (1.0 - _arch_stillness)
	var f: float = time * tuning.life_freq
	life = Vector3(PMPose.wobble(f, _seed_f), 0.0, PMPose.wobble(f * 0.8, _seed_f + 2.0)) * amp
	# Le tremblement nerveux reste la signature du pantin.
	tremor_noise = PMPose.wobble(time * 9.0, _seed_f) * (p.tremor * 0.04 + excitement * 0.015) if gait.puppet else 0.0


func _on_gait_footfall(_limb: int, _world_pos: Vector3, weight: float) -> void:
	_bob_v -= tuning.bob_impulse * weight * p.scale * (1.0 + _arch_weight * tuning.arch_weight_bob)  # le corps encaisse le posé


## Hauteur et pente (tangage, roulis) des appuis réels, espace squelette. Sol plat : rien.
func _support_target(inv: Transform3D) -> Vector3:
	var n: int = gait.walking.size()
	if n == 0 or not gait.initialized or not gait.ground.is_valid() or pivot_basis.y.y < 0.5:
		return Vector3.ZERO
	var sum_y: float = 0.0
	var front := Vector3.ZERO  # (somme y, somme z, nombre)
	var back := Vector3.ZERO
	var right := Vector3.ZERO  # (somme y, somme x, nombre)
	var left := Vector3.ZERO
	for k: int in n:
		var s: Vector3 = gait.support_local(k, inv)
		var home: Vector3 = gait.home_of(k)
		sum_y += s.y
		if home.z > 0.0:
			front += Vector3(s.y, s.z, 1.0)
		else:
			back += Vector3(s.y, s.z, 1.0)
		if home.x > 0.0:
			right += Vector3(s.y, s.x, 1.0)
		elif home.x < 0.0:
			left += Vector3(s.y, s.x, 1.0)
	var tilt_max: float = tuning.support_tilt_max
	var pitch: float = 0.0
	var roll: float = 0.0
	if front.z > 0.0 and back.z > 0.0:
		var dz: float = front.y / front.z - back.y / back.z
		if dz > 0.05:
			pitch = -atan((front.x / front.z - back.x / back.z) / dz)  # sol qui monte : museau levé
	if right.z > 0.0 and left.z > 0.0:
		var dx: float = right.y / right.z - left.y / left.z
		if dx > 0.05:
			roll = atan((right.x / right.z - left.x / left.z) / dx)
	var follow: float = tuning.support_tilt_follow
	return Vector3(sum_y / float(n) * tuning.support_follow,
			clampf(pitch * follow, -tilt_max, tilt_max), clampf(roll * follow, -tilt_max, tilt_max))


## Bassin abaissé si une jambe dépasse leg_reach_limit de sa portée ; descend tout de suite,
## remonte en douceur.
func _lower_pelvis(inv: Transform3D) -> void:
	var need: float = PMPoseLimbs.pelvis_drop(self, inv)
	if need >= _drop:
		_drop = need
	else:
		_drop = lerpf(_drop, need, 1.0 - exp(-pose_dt * tuning.drop_recover))
	if _drop <= 1e-5:
		return
	var shift := Transform3D(Basis.IDENTITY, Vector3.DOWN * _drop)
	body = shift * body
	for b: int in spec.spine:
		deltas[b] = shift * deltas[b]


func _body_pose(inv: Transform3D) -> void:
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
	var lunge: float = act.lunge * (1.0 + _arch_lunge * tuning.arch_boost)
	var sup: Vector3 = springs.follow(SPRING_SUPPORT, _support_target(inv), tuning.support_omega, pose_dt)
	# Hauteur : appuis réels, rebond des posés, bond, respiration, se tasse / se cabre.
	var y: float = sup.x + _bob + gait.hop_air * tuning.hop_body
	y += life_breath * tuning.breath_amp * s * (1.0 + excitement * 2.0)
	y -= act.crouch * spec.hip_height * 0.28
	y -= _arch_crouch * tuning.arch_crouch * spec.hip_height  # archétype tassé (bassin plus bas)
	y += act.rear * 0.12 * s
	if p.plan == P.FLOATER:
		y += sin(time * 0.9 + _seed_f) * 0.1 * s
	if p.has_fx(&"melt"):
		y -= (0.5 + 0.5 * sin(time * 0.3)) * 0.04 * s
	# Inclinaison avant (positive = penché / museau bas), roulis, lacet.
	var pitch: float = moving * 0.08 + lunge * 0.35 - act.rear * 0.45 + act.sniff * 0.3 + act.crouch * 0.15
	pitch += _arch_lean * tuning.arch_lean  # archétype penché
	pitch += sup.y - gait.pitch_hint * tuning.gait_pitch  # pieds avant levés : museau levé
	if p.plan == P.FLOATER:
		pitch += clampf(velocity_local.z, -1.0, 1.0) * 0.25
	# Roulis : le poids passe sur les pieds posés (côté levé qui remonte), couche de vie.
	var roll_gain: float = tuning.gait_roll * (0.5 + p.sway) * (tuning.stagger_roll if p.gait == GA.STAGGER else 1.0)
	roll_gain *= 1.0 + _arch_sway
	var roll: float = act.sway + sup.z - gait.roll_hint * roll_gain + life.x * tuning.life_roll + tremor_noise
	if p.has_fx(&"stilts"):
		roll += sin(time * 1.1) * 0.07  # funambule : balancier lent, sa signature
	if p.asym > 0.4:
		roll += (p.asym - 0.4) * 0.3  # penche du côté le plus lourd
	var yaw: float = 0.0
	if gait.puppet:
		yaw = act.tic_body * 0.25 * signf(sin(time * 13.0 + _seed_f))  # saccade de pantin
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)
	var offset := Vector3(0.0, y, lunge * 0.35 * s)
	body = Transform3D(rot, pivot_pt + offset - rot * pivot_pt)
	# Le ventre ne traverse pas le sol (tassé, penché, rebond) : relevé si besoin.
	var lift: float = 0.0
	for k: int in spec.spine.size():
		lift = maxf(lift, bone_below[spec.spine[k]] - (body * joints[k]).y - 0.005)
	if lift > 0.0 and p.plan != P.FLOATER:
		body.origin.y += lift
	# Onde latérale (serpent, mille-pattes, se tord) et torsion de la colonne.
	var wave_amp: float = 0.0
	if p.plan == P.SERPENT:
		wave_amp = 0.18 * s * (0.35 + moving)
	elif p.plan == P.CENTIPEDE or p.gait == GA.WRITHE:
		wave_amp = 0.06 * s * (0.3 + moving)
	wave_amp *= 1.0 + _arch_wave * tuning.arch_boost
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
