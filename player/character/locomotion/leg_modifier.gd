class_name LegModifier
extends SkeletonModifier3D
## Bassin, jambes et pieds, juste après l'animation : élan du corps (BodyMotor), pieds gardés à leur
## place dans le monde (FootPlant) et posés sur le terrain (GroundProbe), bassin abaissé pour que les
## deux pieds touchent, puis IK à deux os. Coupé en l'air, allégé de loin, arrêté hors champ.
## (TwoBoneIK3D de Godot ne convient pas : sur ces modèles le pied n'est pas enfant du tibia.)

const MAX_STEP := 0.1

var settings: LocomotionSettings
var motor: GaitMotor
var body: BodyMotor
var rig: FootRig
var feet: Array[FootPlant] = []
var probe: GroundProbe
## Décalage vertical du bassin dû au terrain (m).
var pelvis: float = 0.0
## Corps du joueur, ignoré par les rayons.
var who: CollisionObject3D
## Joueur dont on ne voit que l'ombre : terrain vérifié rarement.
var shadow_only: bool = false

var _parts: Array[FootRig.Foot] = [FootRig.Foot.new(), FootRig.Foot.new()]
var _pelvis := Vector2.ZERO
var _drop := Vector2.ZERO
var _torso: int = -1
var _frame: int = 0
var _every: int = 1
var _seen: bool = true
var _last_yaw: float = 0.0
var _turn: float = 0.0
var _last_base := Vector3.INF
var _knee_dir: Array[Vector3] = [Vector3.BACK, Vector3.BACK]


static func create(p_motor: GaitMotor, p_body: BodyMotor, model: CharacterModel) -> LegModifier:
	var m := LegModifier.new()
	m.name = "Legs"
	m.settings = p_motor.settings
	m.motor = p_motor
	m.body = p_body
	m.rig = FootRig.create(model.skeleton)
	m.probe = GroundProbe.new(m.settings)
	m.feet = [FootPlant.new(m.settings), FootPlant.new(m.settings)]
	m._torso = model.skeleton.find_bone("Torso")
	p_motor.first_foot = m.trailing_foot
	return m


## Pied resté le plus en arrière dans la direction dir (repère du corps) : il part le premier.
func trailing_foot(dir: Vector2) -> int:
	var d: Vector3 = global_basis * Vector3(dir.x, 0.0, dir.y)
	return 0 if feet[0].pos.dot(d) <= feet[1].pos.dot(d) else 1


func _process_modification_with_delta(p_delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or motor == null or not is_inside_tree():
		return
	var dt: float = clampf(p_delta, 0.0, MAX_STEP)
	_frame += 1
	var world: Transform3D = sk.global_transform
	if _frame % 15 == 1:
		_update_detail(world.origin)
	if not _seen:
		_last_base = Vector3.INF
		return
	if world.origin.distance_to(_last_base) > 1.5:
		for f: FootPlant in feet:
			f.reset()
		_last_yaw = _yaw_of(world.basis)
	_last_base = world.origin
	_track_turn(world.basis, dt)
	_read_feet(sk, world)
	var air: bool = motor.grounded < 0.5
	_sense_ground(world, air)
	if not air and not motor.moving:
		_replace_feet()
	for s: int in 2:
		feet[s].step(dt, world.origin.y, motor.moving and motor.amount > 0.1, motor.planted(s), motor.swing(s), air)
	_move_body(sk, world, dt)
	_place_legs(sk, world)


func _update_detail(at: Vector3) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	_seen = true
	_every = 4 if shadow_only else 1
	if cam == null or shadow_only:
		return
	var d: float = cam.global_position.distance_to(at)
	_seen = d < settings.unseen_distance or cam.is_position_in_frustum(at + Vector3.UP) or cam.is_position_in_frustum(at)
	if d > settings.far_distance:
		_every = 0
	elif d > settings.near_distance:
		_every = settings.far_every


func _track_turn(basis: Basis, dt: float) -> void:
	var now: float = _yaw_of(basis)
	if dt > 0.0:
		var speed: float = angle_difference(_last_yaw, now) / dt
		_turn = lerpf(speed, _turn, Damp.decay(14.0, dt))
	_last_yaw = now


## Vitesse de rotation du corps affiché (rad/s, positive vers la gauche).
func turn_speed() -> float:
	return _turn


static func _yaw_of(b: Basis) -> float:
	return atan2(b.z.x, b.z.z)


func _read_feet(sk: Skeleton3D, world: Transform3D) -> void:
	for s: int in 2:
		var part: FootRig.Foot = _parts[s]
		rig.decompose(s, sk.get_bone_global_pose(rig.foot[s]), part)
		feet[s].want = world * part.anchor
		feet[s].want_yaw = part.yaw + _last_yaw
		feet[s].want_lift = part.lift


func _sense_ground(world: Transform3D, air: bool) -> void:
	var base: float = world.origin.y
	if air or _every == 0:
		for f: FootPlant in feet:
			f.set_ground(base, Vector3.UP)
		return
	if who != null:
		probe.exclude(who)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for s: int in 2:
		var f: FootPlant = feet[s]
		# Pied posé : son sol ne bouge pas. En vol : sonde à l'endroit où il est.
		var planted: bool = f.mode == FootPlant.Mode.PLANTED and not f.needs_ground
		if (planted and _frame % 30 != s) or (_frame + s) % _every != 0:
			continue
		var turn := Basis(Vector3.UP, f.yaw)
		var at: Vector3 = f.want if f.mode == FootPlant.Mode.AIR or (f.needs_ground and f.mode != FootPlant.Mode.PLANTED) else f.pos
		probe.probe(space, at + turn * rig.heel[s], at + turn * rig.ball[s], base)
		var y: float = probe.height_at(at)
		var n: Vector3 = probe.normal
		# En vol : le pied passe au-dessus du sol qui l'attend (marche suivante, montée).
		var high: float = -INF
		if f.mode == FootPlant.Mode.SWING or f.mode == FootPlant.Mode.STEP:
			var ahead: Vector3 = at + f.velocity() * settings.look_ahead * f.remaining()
			probe.probe(space, ahead + turn * rig.heel[s], ahead + turn * rig.ball[s], base)
			if probe.hit:
				high = probe.height_at(ahead)
		f.set_ground(y, n, high)


## À l'arrêt, un seul pied à la fois se replace : celui qui en a le plus besoin.
func _replace_feet() -> void:
	for f: FootPlant in feet:
		if f.mode != FootPlant.Mode.PLANTED:
			return
	var s: int = 0 if feet[0].need() >= feet[1].need() else 1
	if feet[s].need() < 1.0:
		return
	var fast: float = clampf(absf(_turn) / deg_to_rad(settings.step_fast_turn), 0.0, 1.0)
	feet[s].begin_step(lerpf(settings.step_time, settings.step_time_fast, fast))


func _move_body(sk: Skeleton3D, world: Transform3D, dt: float) -> void:
	var ground: float = smoothstep(0.0, 1.0, motor.grounded)
	var low: float = minf(feet[0].height(world.origin.y), feet[1].height(world.origin.y))
	_pelvis = Damp.spring(_pelvis, clampf(low, -settings.pelvis_down, settings.pelvis_up) * ground, settings.pelvis_stiffness, dt)
	var g: Transform3D = sk.get_bone_global_pose(rig.body)
	g.origin += body.offset + Vector3.UP * _pelvis.x
	g.basis = body.tilt * g.basis
	sk.set_bone_global_pose(rig.body, g)
	# Bassin assez bas pour que les pieds posés restent atteignables.
	var drop: float = 0.0
	var inv: Transform3D = world.affine_inverse()
	for s: int in 2:
		var to: Vector3 = sk.get_bone_global_pose(rig.thigh[s]).origin - _target(s, inv).origin
		var l: float = rig.leg_len(s) * 0.997
		var flat: float = minf(Vector2(to.x, to.z).length(), l * 0.9)
		drop = maxf(drop, to.y - sqrt(l * l - flat * flat))
	# Rattrapage rapide mais lissé : près de l'extension, le besoin varie très vite.
	var rate: float = settings.reach_stiffness * (3.0 if drop * ground > _drop.x else 1.0)
	_drop = Damp.spring(_drop, drop * ground, rate, dt)
	pelvis = _pelvis.x - _drop.x
	g.origin.y -= _drop.x
	sk.set_bone_global_pose(rig.body, g)
	var t: Transform3D = sk.get_bone_global_pose(_torso)
	t.basis = Basis(Vector3.RIGHT, -body.breath) * t.basis
	sk.set_bone_global_pose(_torso, t)


## Pose voulue du pied s dans le repère du squelette.
func _target(s: int, inv: Transform3D) -> Transform3D:
	var f: FootPlant = feet[s]
	var part: FootRig.Foot = _parts[s]
	var up: Vector3 = (inv.basis * f.normal).normalized()
	return rig.compose(s, inv * f.pos, f.yaw - _last_yaw, part.tilt, f.lift, up)


func _place_legs(sk: Skeleton3D, world: Transform3D) -> void:
	var inv: Transform3D = world.affine_inverse()
	for s: int in 2:
		var target: Transform3D = _target(s, inv)
		var thigh: Transform3D = sk.get_bone_global_pose(rig.thigh[s])
		var shin: Transform3D = sk.get_bone_global_pose(rig.shin[s])
		var tip: Vector3 = shin * Vector3(0.0, rig.shin_len[s], 0.0)
		# Le genou suit l'orientation du pied, à moitié.
		var bend := Basis(Vector3.UP, angle_difference(_parts[s].yaw, feet[s].yaw - _last_yaw) * 0.5)
		var hint: Vector3 = thigh.origin + bend * (shin.origin - thigh.origin)
		# Genou vers l'avant du pied posé, vers l'avant du corps quand le pied est levé.
		var up: float = clampf(feet[s].lift / 0.1, 0.0, 1.0)
		var ahead: Vector3 = (Basis(Vector3.UP, feet[s].yaw - _last_yaw) * Vector3.BACK).lerp(Vector3.BACK, up)
		# Le genou garde son côté d'une image à l'autre (pas de bascule quand la jambe se tend).
		var knee: Vector3 = rig.solve_knee(s, thigh.origin, target.origin, hint, ahead + _knee_dir[s] * 0.7)
		_knee_dir[s] = (knee - (thigh.origin + target.origin) * 0.5).normalized()
		sk.set_bone_global_pose(rig.thigh[s], Transform3D(FootRig.swing(thigh.basis, shin.origin - thigh.origin, knee - thigh.origin), thigh.origin))
		var reach: Vector3 = target.origin - knee
		if reach.length() > rig.shin_len[s] + 0.002:
			target.origin = knee + reach.normalized() * rig.shin_len[s]
		sk.set_bone_global_pose(rig.shin[s], Transform3D(FootRig.swing(shin.basis, tip - shin.origin, target.origin - knee), knee))
		sk.set_bone_global_pose(rig.foot[s], target)
