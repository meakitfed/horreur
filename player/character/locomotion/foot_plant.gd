class_name FootPlant
extends RefCounted
## Un pied dans le monde. Posé, il reste à sa place quoi que fasse le corps ; il se libère quand
## l'allure le fait décoller (SWING), quand il est trop loin de sa place au repos (STEP : petit pas de
## replacement, rotation sur place) ou quand le corps quitte le sol (AIR). À chaque changement, l'écart
## avec l'animation est gardé puis résorbé : jamais de saut.

enum Mode { PLANTED, SWING, STEP, AIR }

var mode: Mode = Mode.AIR
## Sortie : point au sol (monde), lacet (monde), levée au-dessus du sol, normale du sol.
var pos := Vector3.ZERO
var yaw: float = 0.0
var lift: float = 0.0
var normal := Vector3.UP
## Entrées de l'image : place voulue par l'animation, dans le monde.
var want := Vector3.ZERO
var want_yaw: float = 0.0
var want_lift: float = 0.0
## Le sol sous ce pied est à sonder sans attendre (après une téléportation).
var needs_ground: bool = true

var _set: LocomotionSettings
var _off := Vector3.ZERO
var _off_yaw: float = 0.0
var _off_lift: float = 0.0
var _swing0: float = 0.0
var _swing: float = 0.0
var _from := Vector3.ZERO
var _from_yaw: float = 0.0
var _t: float = 0.0
var _time: float = 0.3
## Hauteur du sol sous le pied par rapport aux pieds du joueur (ressort), et cible.
var _rel := Vector2.ZERO
var _ground: float = 0.0
var _ahead: float = 0.0
## Sol quitté au décollage.
var _takeoff: float = 0.0
var _plant_y: float = 0.0
var _off_y: float = 0.0
var _ready: bool = false
var _velocity := Vector3.ZERO


func _init(p_settings: LocomotionSettings) -> void:
	_set = p_settings


## Écart (m) et écart de lacet entre le pied posé et sa place voulue.
func error() -> Vector2:
	return Vector2(Vector2(pos.x - want.x, pos.z - want.z).length(), angle_difference(yaw, want_yaw))


## Besoin de se replacer (1 : au seuil).
func need() -> float:
	var e: Vector2 = error()
	return maxf(e.x / _set.step_distance, absf(e.y) / deg_to_rad(_set.step_yaw))


## Hauteur du sol sous le pied, relative à base_y.
func height(base_y: float) -> float:
	return pos.y - base_y


## Repart de la pose animée (première image, téléportation, retour dans le champ).
func reset() -> void:
	_ready = false
	needs_ground = true


## Sol sous le pied (y, normale) ; ahead : sol plus haut qui l'attend en vol (marche suivante).
func set_ground(y: float, n: Vector3, ahead: float = -INF) -> void:
	_ahead = maxf(y, ahead)
	_ground = y
	normal = n
	needs_ground = false
	if mode == Mode.PLANTED and absf(y - _plant_y) > 0.002:
		_plant_y = y
		_off_y = pos.y - y


## Part du vol qui reste (1 : vient de décoller, 0 : se pose ou posé).
func remaining() -> float:
	match mode:
		Mode.SWING:
			return 1.0 - _swing
		Mode.STEP:
			return 1.0 - _t
	return 0.0


## Vitesse horizontale du pied dans le monde (m/s), pour sonder le sol là où il va se poser.
func velocity() -> Vector3:
	return _velocity


## Commence un petit pas vers la place voulue, en time secondes.
func begin_step(time: float) -> void:
	_takeoff = pos.y
	mode = Mode.STEP
	_from = pos
	_from_yaw = yaw
	_t = 0.0
	_time = time
	_off_lift = lift - want_lift


## gait : les jambes suivent l'allure ; stance, swing : phase de ce pied ; air : corps en l'air.
func step(dt: float, base_y: float, gait: bool, stance: bool, swing: float, air: bool) -> void:
	if not _ready:
		_ready = true
		mode = Mode.AIR if air else Mode.PLANTED
		pos = Vector3(want.x, _ground, want.z)
		yaw = want_yaw
		_off = Vector3.ZERO
		_off_yaw = 0.0
		_off_lift = 0.0
		_off_y = 0.0
		_plant_y = _ground
		_rel = Vector2(_ground - base_y, 0.0)
	_swing = swing
	_switch(gait, stance, swing, air)
	var old_y: float = pos.y
	var old := pos
	var extra: float = 0.0
	match mode:
		Mode.PLANTED:
			_drag(gait)
		Mode.SWING:
			var keep: float = (1.0 - smoothstep(0.0, 0.92, swing)) / maxf(1.0 - smoothstep(0.0, 0.92, _swing0), 0.02)
			pos = want + _off * minf(keep, 1.0)
			yaw = want_yaw + _off_yaw * minf(keep, 1.0)
		Mode.STEP:
			_t = minf(_t + dt / _time, 1.0)
			# Le pied se lève avant de partir et se pose après être arrivé.
			var k: float = smoothstep(0.15, 0.85, _t)
			pos = _from.lerp(want, k)
			yaw = lerp_angle(_from_yaw, want_yaw, k)
			var far: float = clampf(0.45 + _from.distance_to(want) / 0.35, 0.0, 1.0)
			extra = sqrt(maxf(sin(PI * _t), 0.0)) * _set.step_height * far
		Mode.AIR:
			var keep: float = Damp.decay(_set.settle_rate, dt)
			_off *= keep
			_off_yaw *= keep
			pos = want + _off
			yaw = want_yaw + _off_yaw
	if mode == Mode.PLANTED:
		_off_y *= Damp.decay(_set.settle_rate * 3.0, dt)
		pos.y = _plant_y + _off_y
		_rel = Vector2(pos.y - base_y, (pos.y - old_y) / maxf(dt, 0.001))
	else:
		# En vol : du sol quitté vers le sol visé, jamais sous le sol survolé ; marche montée ou
		# descendue : le pied se lève d'autant plus.
		var target: float = _ground
		if mode != Mode.AIR:
			var u: float = 1.0 - remaining()
			target = maxf(_ground, lerpf(_takeoff, _ahead, smoothstep(0.0, 0.4, u)))
			extra += sin(PI * u) * minf(absf(_ahead - _takeoff), _set.pelvis_down) * 0.5
		_rel = Damp.spring(_rel, target - base_y, _set.foot_stiffness, dt)
		pos.y = base_y + _rel.x
	if dt > 0.0:
		var v := Vector3(pos.x - old.x, 0.0, pos.z - old.z) / dt
		_velocity = v.lerp(_velocity, Damp.decay(20.0, dt))
	_off_lift *= Damp.decay(_set.settle_rate, dt)
	# Posé, le pied touche le sol (seul compte le déroulé), même si le mélange des clips le soulève.
	var anim_lift: float = 0.0 if mode == Mode.PLANTED else want_lift
	lift = maxf(anim_lift + extra + _off_lift, 0.0)


func _switch(gait: bool, stance: bool, swing: float, air: bool) -> void:
	if air:
		if mode != Mode.AIR:
			mode = Mode.AIR
			_keep_offset()
		return
	if mode == Mode.AIR:
		_plant()
	if gait:
		if stance:
			if mode != Mode.PLANTED:
				_plant()
		elif mode != Mode.SWING:
			mode = Mode.SWING
			_swing0 = swing
			_keep_offset()
	elif mode == Mode.SWING:
		begin_step(_set.step_time * 0.8)
	elif mode == Mode.STEP and _t >= 1.0:
		_plant()


func _keep_offset() -> void:
	_takeoff = _ground if mode == Mode.AIR else pos.y
	_off_lift = lift - want_lift
	_off = Vector3(pos.x - want.x, 0.0, pos.z - want.z)
	_off_yaw = angle_difference(want_yaw, yaw)


func _plant() -> void:
	_off_lift = lift
	mode = Mode.PLANTED
	needs_ground = true
	_plant_y = _ground
	_off_y = pos.y - _ground


## Pied posé trop loin de l'animation (accélération brutale, poussée) : il est entraîné.
func _drag(gait: bool) -> void:
	var limit: float = _set.drag_limit if gait else _set.drag_limit * 1.6
	var d := Vector3(pos.x - want.x, 0.0, pos.z - want.z)
	if d.length() > limit:
		d = d.normalized() * limit
		pos = Vector3(want.x + d.x, pos.y, want.z + d.z)
	var most: float = deg_to_rad(_set.drag_yaw)
	yaw = want_yaw + clampf(angle_difference(want_yaw, yaw), -most, most)
