class_name GrandMaigreLocomotion
extends MonsterLocomotion
## Animation entièrement procédurale du Grand Maigre :
## - quatre appuis posés au sol par raycast, pas déclenchés quand l'appui s'éloigne trop de sa position idéale
##   (un membre à la fois en rôdant, par paires diagonales en charge), trajectoire « qui agrippe » ;
## - posture : bosse du dos, dressé sur les pattes arrière pour observer (rear_target), ramassé et tordu
##   dans les passages étroits ;
## - tête à mouvements saccadés (fixe, puis claque vers une nouvelle direction), penchée, capable de pivoter presque à l'envers ;
## - tremblements, spasmes, respiration, mâchoire pendante.
## Le cerveau (Monster) ne fait que régler les cibles publiques héritées de MonsterLocomotion.

const ARM_L: int = GrandMaigrePose.ARM_L
const ARM_R: int = GrandMaigrePose.ARM_R
const LEG_L: int = GrandMaigrePose.LEG_L
const LEG_R: int = GrandMaigrePose.LEG_R
const MAX_YAW: float = 2.6
const MAX_PITCH: float = 1.15

@export var rig: GrandMaigreRig
## Couches sur lesquelles les membres se posent et qui comptent pour les passages étroits.
@export_flags_3d_physics var ground_mask: int = 1
## Vitesse à laquelle l'animation considère la créature « en pleine course ».
@export var full_speed: float = 7.0

var _pose: GrandMaigrePose = GrandMaigrePose.new()
var _reach: GrandMaigreReach
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0
var _initialized: bool = false

var _planted: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _step_t: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _step_dur: Array[float] = [0.3, 0.3, 0.3, 0.3]
var _stepping: Array[bool] = [false, false, false, false]
var _step_cooldown: float = 0.0
var _still_time: float = 0.0

var _crouch: float = 0.0
var _rear: float = 0.0
var _alert: float = 0.0
var _gallop: float = 0.0
var _jaw: float = 0.1
var _arm_free: float = 0.0
var _squeeze: float = 0.0
var _squeeze_target: float = 0.0
var _ceiling_crouch: float = 0.0
var _rear_limit: float = 1.0
var _roll_sign: float = 1.0
var _probe_timer: float = 0.0
## Place libre devant le torse (0..1) : la créature se ramasse face à un mur au lieu d'y planter la tête.
var _front: float = 1.0
var _front_target: float = 1.0

var _head_dir: Vector3 = Vector3.FORWARD
var _head_goal: Vector3 = Vector3.FORWARD
var _saccade_timer: float = 0.0
var _head_roll: float = 0.0
var _head_roll_goal: float = 0.0
var _roll_timer: float = 0.0
var _head_pos_world: Vector3 = Vector3.ZERO

var _spasm: float = 0.0
var _spasm_seed: Vector3 = Vector3.ZERO
var _spasm_timer: float = 2.0


func _ready() -> void:
	super()
	_rng.randomize()
	if _body != null:
		_reach = GrandMaigreReach.new(_body, ground_mask)
	if rig == null:
		rig = get_parent().get_node_or_null(^"Rig") as GrandMaigreRig


## Replace les quatre appuis sous la créature (après une téléportation par exemple).
func snap_feet() -> void:
	if _body == null:
		return
	_reach.refresh(_excluded)
	for i: int in 4:
		_planted[i] = _reach.ground_at(_body.global_transform * _home(i))
		_stepping[i] = false
	_initialized = true


## Spasme nerveux : torsion brutale du torse et de la tête qui se résorbe vite.
func twitch(strength: float = 1.0) -> void:
	_spasm = maxf(_spasm, strength)
	_spasm_seed = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))


func set_eye_glow(value: float) -> void:
	rig.eye_glow = value


func get_eye_position() -> Vector3:
	if rig != null and rig.skeleton != null:
		return rig.get_eye_global_position()
	return _body.global_position + Vector3.UP * 1.3


func get_look_direction() -> Vector3:
	return (_body.global_transform.basis * _head_dir).normalized()


func _physics_process(delta: float) -> void:
	if _body == null or rig == null:
		return
	if not _initialized:
		snap_feet()
	_time += delta
	_reach.refresh(_excluded)
	_smooth_params(delta)
	_probe_environment(delta)
	_update_feet(delta)
	_update_spasms(delta)
	_build_pose(delta)
	_pose.reach = _reach
	_pose.space = rig.skeleton.global_transform
	rig.apply_pose(_pose, _time)


# --------------------------------------------------------------------------- paramètres

func _smooth_params(delta: float) -> void:
	var k_slow: float = 1.0 - exp(-3.0 * delta)
	var k_mid: float = 1.0 - exp(-6.0 * delta)
	var k_fast: float = 1.0 - exp(-14.0 * delta)
	_crouch = lerpf(_crouch, maxf(crouch_target, _ceiling_crouch), k_mid)
	_rear = lerpf(_rear, minf(rear_target, _rear_limit), k_slow)
	_alert = lerpf(_alert, alert_target, k_mid)
	_gallop = lerpf(_gallop, gallop_target, k_mid)
	_squeeze = lerpf(_squeeze, _squeeze_target, k_mid)
	_front = lerpf(_front, _front_target, k_fast)
	var jaw_noise: float = sin(_time * 17.0) * 0.03 * tremble + maxf(0.0, sin(_time * 1.1)) * 0.06
	_jaw = lerpf(_jaw, jaw_target + jaw_noise, k_fast)
	var free_goal: float = 1.0 if (_rear > 0.45 or grab_amount > 0.05) else 0.0
	var was_free: bool = _arm_free > 0.5
	_arm_free = move_toward(_arm_free, free_goal, delta * 2.5)
	if was_free and _arm_free <= 0.5:
		# Les mains reviennent au sol : on force un pas pour chacune.
		for i: int in [ARM_L, ARM_R]:
			_planted[i] = rig.get_limb_tip_global_position(i)


## Rayons latéraux et vers le plafond : se tordre dans les portes, ne pas se dresser sous un toit.
func _probe_environment(delta: float) -> void:
	_probe_timer -= delta
	if _probe_timer > 0.0:
		return
	_probe_timer = 0.1
	var xf: Transform3D = _body.global_transform
	var center: Vector3 = xf * Vector3(0.0, 1.0, -0.4)
	var left: float = _reach.distance(center, xf * Vector3(-1.2, 1.0, -0.4))
	var right: float = _reach.distance(center, xf * Vector3(1.2, 1.0, -0.4))
	var width: float = left + right
	var target: float = clampf((2.1 - width) / 1.1, 0.0, 1.0)
	if _squeeze_target < 0.05 and target > 0.05:
		_roll_sign = -1.0 if left < right else 1.0
	_squeeze_target = target
	var ahead: float = _reach.distance(center, xf * Vector3(0.0, 1.0, -2.2))
	_front_target = clampf(ahead / 1.6, 0.3, 1.0)
	var ground_y: float = (_planted[LEG_L].y + _planted[LEG_R].y) * 0.5
	var up: float = _reach.distance(center, center + Vector3.UP * 2.2)
	var ceiling: float = center.y + up - ground_y
	_ceiling_crouch = clampf((2.0 - ceiling) / 0.8, 0.0, 0.8)
	_rear_limit = clampf((ceiling - 2.4) / 0.6, 0.0, 1.0)


## Position idéale d'un appui, en local.
func _home(i: int) -> Vector3:
	var sx: float = -1.0 if i % 2 == 0 else 1.0
	var width: float = lerpf(1.0, 0.3, _squeeze)
	if i < 2:
		return Vector3(sx * 0.85 * width, 0.0, lerpf(-1.4, -1.55, _gallop) * lerpf(0.55, 1.0, _front))
	return Vector3(sx * 0.68 * width, 0.0, lerpf(lerpf(0.85, 1.0, _gallop), 0.35, _rear))


# --------------------------------------------------------------------------- pas

func _update_feet(delta: float) -> void:
	var vel := Vector3(_body.velocity.x, 0.0, _body.velocity.z)
	var speed: float = vel.length()
	var frac: float = clampf(speed / full_speed, 0.0, 1.0)
	var dur: float = lerpf(0.36, 0.15, frac)
	var trigger: float = lerpf(0.42, 1.0, frac)
	# Presque immobile : un membre à la fois, lent et inquiétant. En marche : paires diagonales.
	var max_concurrent: int = 1 if speed < 0.7 else 2
	var lead: float = dur + (0.3 if speed < 2.6 else 0.1)
	_still_time = _still_time + delta if speed < 0.1 else 0.0
	_step_cooldown -= delta

	var stepping_count: int = 0
	for i: int in 4:
		if _stepping[i]:
			_step_t[i] += delta / _step_dur[i]
			if _step_t[i] >= 1.0:
				_stepping[i] = false
				_planted[i] = _to[i]
				foot_planted.emit(_to[i], i < 2, 0.35 + frac * 0.65)
				if speed < 0.7:
					# Démarche hésitante : petite pause irrégulière entre deux pas.
					_step_cooldown = _rng.randf_range(0.0, 0.22)
			else:
				stepping_count += 1

	var xf: Transform3D = _body.global_transform
	var best: int = -1
	var best_err: float = 0.0
	for i: int in 4:
		if _stepping[i] or (i < 2 and _arm_free > 0.5):
			continue
		var predicted: Vector3 = xf * _home(i) + vel * lead
		var err: float = Vector2(_planted[i].x - predicted.x, _planted[i].z - predicted.z).length()
		if err > 4.0 or (err > 0.2 and _reach.cut_off(_planted[i])):
			_planted[i] = _reach.ground_at(predicted)
			continue
		var threshold: float = trigger
		if _still_time > 0.5:
			threshold = 0.12
		if err > threshold and err > best_err:
			# Un appui très en retard part quoi qu'il arrive (sinon la patte traînerait).
			var urgent: bool = err > threshold * 2.5 and stepping_count < 3
			if stepping_count >= max_concurrent and not urgent:
				continue
			if stepping_count == 1 and not _stepping[_diagonal(i)] and not urgent:
				continue
			if stepping_count == 0 and _step_cooldown > 0.0:
				continue
			best = i
			best_err = err
	if best >= 0:
		var predicted_best: Vector3 = xf * _home(best) + vel * lead
		_stepping[best] = true
		_step_t[best] = 0.0
		_step_dur[best] = dur * _rng.randf_range(0.85, 1.15)
		_from[best] = _planted[best]
		_to[best] = _reach.ground_at(predicted_best)
		# Au trot, le partenaire diagonal part en même temps.
		if max_concurrent == 2:
			var partner: int = _diagonal(best)
			if not _stepping[partner] and not (partner < 2 and _arm_free > 0.5):
				var predicted_p: Vector3 = xf * _home(partner) + vel * lead
				_stepping[partner] = true
				_step_t[partner] = 0.0
				_step_dur[partner] = _step_dur[best]
				_from[partner] = _planted[partner]
				_to[partner] = _reach.ground_at(predicted_p)


static func _diagonal(i: int) -> int:
	match i:
		ARM_L:
			return LEG_R
		ARM_R:
			return LEG_L
		LEG_L:
			return ARM_R
	return ARM_L


func _foot_world(i: int) -> Vector3:
	if not _stepping[i]:
		return _planted[i]
	var t: float = clampf(_step_t[i], 0.0, 1.0)
	var eased: float = 1.0 - pow(1.0 - t, 2.4)
	var dist: float = _from[i].distance_to(_to[i])
	var height: float = clampf(dist * 0.35, 0.12, 0.45) * (1.45 if i < 2 else 1.0)
	return _from[i].lerp(_to[i], eased) + Vector3.UP * height * pow(sin(PI * t), 0.7)


# --------------------------------------------------------------------------- spasmes

func _update_spasms(delta: float) -> void:
	_spasm = maxf(0.0, _spasm - delta * 4.5)
	_spasm_timer -= delta
	if _spasm_timer <= 0.0:
		_spasm_timer = _rng.randf_range(1.5, 6.0)
		if _rng.randf() < tremble:
			twitch(_rng.randf_range(0.4, 1.0) * tremble)


# --------------------------------------------------------------------------- pose

func _build_pose(delta: float) -> void:
	var xf: Transform3D = _body.global_transform
	var inv: Transform3D = xf.affine_inverse()
	var local_feet: Array[Vector3] = []
	for i: int in 4:
		local_feet.append(inv * _foot_world(i))
	# Hauteur du sol sous chaque appui (sans l'arc du pas, pour que le corps ne saute pas).
	var ground: Array[float] = []
	for i: int in 4:
		var g: Vector3 = _planted[i]
		if _stepping[i]:
			g = _from[i].lerp(_to[i], clampf(_step_t[i], 0.0, 1.0))
		ground.append((inv * g).y)
	var rear_y: float = (ground[LEG_L] + ground[LEG_R]) * 0.5
	var front_y: float = rear_y
	if _arm_free < 0.5:
		front_y = lerpf((ground[ARM_L] + ground[ARM_R]) * 0.5, rear_y, _arm_free)
	var in_air: int = 0
	for i: int in 4:
		if _stepping[i]:
			in_air += 1

	var crouch: float = maxf(_crouch, _squeeze * 0.6)
	var hip_h: float = lerpf(lerpf(1.15, 1.0, _gallop), 0.72, crouch)
	var chest_h: float = lerpf(lerpf(1.32, 1.02, _gallop), 0.72, crouch)
	var breath: float = sin(_time * 1.15) * 0.018
	var bob: float = 0.035 * float(in_air) * (1.0 - _rear)
	var noise := Vector3(sin(_time * 31.0), sin(_time * 27.0 + 1.0), sin(_time * 23.0 + 2.0)) * 0.006 * tremble

	var hip_walk := Vector3(0.0, rear_y + hip_h + bob, 0.4)
	var chest_walk := Vector3(0.0, front_y + chest_h + breath + bob, lerpf(-0.75, -0.85, _gallop) * lerpf(0.6, 1.0, _front))
	var hip_rear := Vector3(0.0, rear_y + 1.25, 0.25)
	var chest_rear := Vector3(0.0, rear_y + 2.3 + breath, -0.05)
	_pose.core = Vector3(0.0, 0.9, 0.0)
	var core: Vector3 = xf * _pose.core
	_pose.hip = inv * _reach.clip(core, xf * hip_walk.lerp(hip_rear, _rear), 0.3)
	_pose.chest_top = inv * _reach.clip(core, xf * chest_walk.lerp(chest_rear, _rear), 0.25) + noise
	var spine_dir: Vector3 = (_pose.chest_top - _pose.hip).normalized()
	var dorsal: Vector3 = Vector3.RIGHT.cross(spine_dir).normalized()
	var hump: float = lerpf(lerpf(0.3, 0.12, _gallop), 0.16, _rear) + crouch * 0.08
	_pose.spine_ctrl = (_pose.hip + _pose.chest_top) * 0.5 + dorsal * hump
	_pose.spine_roll = _squeeze * 0.95 * _roll_sign + _spasm * _spasm_seed.x * 0.5

	_update_head(delta, inv)
	var yaw: float = atan2(-_head_dir.x, -_head_dir.z)
	var head_h: float = lerpf(lerpf(-0.14, 0.22, _alert), -0.05, _gallop)
	var head_offset: Vector3 = Vector3(0.0, head_h + (1.0 - _front) * 0.3, -0.72 * _front).rotated(Vector3.UP, yaw * 0.45)
	var rear_offset := Vector3(0.0, 0.3, -0.38).rotated(Vector3.UP, yaw * 0.3)
	var head_pos: Vector3 = _pose.chest_top + head_offset.lerp(rear_offset, _rear)
	head_pos = head_pos.lerp(head_pos + Vector3.DOWN * 0.25, _squeeze)
	if lunge_amount > 0.0:
		var lunge_local: Vector3 = inv * lunge_target
		var reach: Vector3 = (lunge_local - _pose.chest_top).limit_length(1.7)
		head_pos = head_pos.lerp(_pose.chest_top + reach, clampf(lunge_amount, 0.0, 1.0))
	var from_chest: Vector3 = xf * _pose.chest_top
	head_pos = inv * _reach.clip(from_chest, xf * head_pos, GrandMaigreRig.HEAD_LEN * 0.8)
	_pose.head_pos = head_pos
	_head_pos_world = xf * head_pos
	_pose.neck_ctrl = (_pose.chest_top + head_pos) * 0.5 + Vector3.UP * lerpf(0.2, 0.05, _gallop) + dorsal * 0.05
	var dir_noise := Vector3(sin(_time * 19.0), sin(_time * 13.0 + 3.0), 0.0) * 0.012 * tremble
	var spasm_turn := Vector3(_spasm_seed.y, _spasm_seed.z * 0.4, 0.0) * _spasm * 0.35
	_pose.head_dir = (_head_dir + dir_noise + spasm_turn).normalized()
	_pose.head_roll = _head_roll + _spasm * _spasm_seed.z * 0.6 + _squeeze * 1.2 * _roll_sign
	_pose.jaw_open = _jaw

	# Membres.
	var free_sway: float = _time
	for i: int in 4:
		var sx: float = -1.0 if i % 2 == 0 else 1.0
		var is_arm: bool = i < 2
		var step_phase: float = sin(PI * clampf(_step_t[i], 0.0, 1.0)) if _stepping[i] else 0.0
		if is_arm:
			var planted_target: Vector3 = local_feet[i] + Vector3.UP * 0.2
			var planted_dir: Vector3 = Vector3(sx * 0.15, -0.85, -0.5).lerp(Vector3(sx * 0.1, -0.35, -0.9), step_phase).normalized()
			var shoulder: Vector3 = _pose.chest_top + Vector3(sx * 0.2, -0.05, 0.1)
			var free_target: Vector3 = shoulder + Vector3(sx * 0.22 + sin(free_sway * 1.3 + float(i)) * 0.07, -1.75, -0.4 + cos(free_sway * 0.9 + float(i) * 2.0) * 0.1)
			var free_dir := Vector3(0.0, -1.0, -0.15)
			if grab_amount > 0.0:
				var g: Vector3 = inv * grab_target + Vector3(sx * 0.32, -0.05, 0.12)
				free_target = free_target.lerp(g, clampf(grab_amount, 0.0, 1.0))
				free_dir = free_dir.lerp((g - shoulder).normalized(), clampf(grab_amount, 0.0, 1.0))
			_pose.limb_target[i] = planted_target.lerp(free_target, _arm_free)
			_pose.limb_end_dir[i] = planted_dir.lerp(free_dir.normalized(), _arm_free).normalized()
			_pose.limb_pole[i] = Vector3(sx * 0.65 * (1.0 - _squeeze), 1.0, 0.2 + 0.7 * _squeeze)
			var curl: float = 0.15 * sin(_time * 3.0 + float(i)) * tremble + step_phase * 0.6
			_pose.finger_curl[i] = clampf(lerpf(curl, 0.55 + grab_amount * 0.45, _arm_free), 0.0, 1.0)
		else:
			_pose.limb_target[i] = local_feet[i]
			_pose.limb_end_dir[i] = Vector3(sx * 0.05, -0.9, -0.35).lerp(Vector3(0.0, -0.5, -0.8), step_phase * 0.6).normalized()
			_pose.limb_pole[i] = Vector3(sx * 0.45 * (1.0 - _squeeze), 1.0, -0.35 - 0.3 * _rear)
		_fit_limb(i, delta)
	_pose.finger_spread = 0.45 + 0.15 * _alert


## Garde le membre du bon côté des murs (épaule ou hanche -> coude ou genou -> extrémité).
func _fit_limb(i: int, delta: float) -> void:
	var arm: bool = i < 2
	var end: Vector3 = _pose.limb_end_dir[i] * (GrandMaigreRig.HAND_LEN if arm else GrandMaigreRig.FOOT_LEN)
	var lengths := Vector2(GrandMaigreRig.ARM_UP_LEN, GrandMaigreRig.ARM_LOW_LEN) if arm else Vector2(GrandMaigreRig.THIGH_LEN, GrandMaigreRig.SHIN_LEN)
	var fitted: Array[Vector3] = _reach.fit(i, _pose.chest_top if arm else _pose.hip, _pose.limb_target[i], end, lengths, _pose.limb_pole[i], delta)
	_pose.limb_target[i] = fitted[0]
	_pose.limb_pole[i] = fitted[1]


func _update_head(delta: float, inv: Transform3D) -> void:
	var desired: Vector3 = Vector3.FORWARD
	if has_look_target:
		var from: Vector3 = _head_pos_world if _head_pos_world != Vector3.ZERO else _body.global_position + Vector3.UP * 1.3
		var to_target: Vector3 = look_target - from
		if to_target.length_squared() > 0.01:
			desired = (inv.basis * to_target).normalized()

	_saccade_timer -= delta
	if _saccade_timer <= 0.0:
		match look_mode:
			Look.LOCK:
				_head_goal = desired
				_saccade_timer = _rng.randf_range(0.06, 0.16)
			Look.SCAN:
				_head_goal = _dir_from_angles(_rng.randf_range(-2.4, 2.4), _rng.randf_range(-0.35, 0.35))
				_saccade_timer = _rng.randf_range(0.35, 1.1)
			_:
				if has_look_target:
					_head_goal = desired
				else:
					_head_goal = _dir_from_angles(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.45, 0.05))
				_saccade_timer = _rng.randf_range(0.4, 1.6)
		_head_goal = _clamp_look(_head_goal)

	# Le regard « claque » vers sa nouvelle cible puis se fige.
	_head_dir = _head_dir.slerp(_head_goal, 1.0 - exp(-24.0 * delta)).normalized()

	_roll_timer -= delta
	if _roll_timer <= 0.0:
		if look_mode == Look.LOCK:
			_head_roll_goal = _rng.randf_range(0.35, 0.95) * (-1.0 if _rng.randf() < 0.5 else 1.0)
			_roll_timer = _rng.randf_range(1.2, 3.0)
		else:
			_head_roll_goal = _rng.randf_range(-0.25, 0.25)
			_roll_timer = _rng.randf_range(0.8, 2.5)
	_head_roll = lerpf(_head_roll, _head_roll_goal, 1.0 - exp(-(9.0 if look_mode == Look.LOCK else 4.0) * delta))


static func _dir_from_angles(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


static func _clamp_look(dir: Vector3) -> Vector3:
	var yaw: float = clampf(atan2(-dir.x, -dir.z), -MAX_YAW, MAX_YAW)
	var pitch: float = clampf(asin(clampf(dir.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
	return _dir_from_angles(yaw, pitch)
