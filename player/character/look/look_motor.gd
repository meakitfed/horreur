class_name LookMotor
extends RefCounted
## Calcul du regard, sans nœud : le regard demandé (lacet, tangage) devient un lacet de corps et des
## angles par os, tous sur ressorts. Les os du dos prennent leur part lentement ; la tête, plus
## vive, comble l'écart. Pas interne fixe : même mouvement à 30 et à 120 images par seconde.
## Le regard est déroulé (sans saut à ±180°) : qui tourne par la droite voit son corps suivre par la droite.

const MAX_STEP := 1.0 / 120.0

var profile: LookProfile
## Le corps ne tourne pas (aperçu du menu).
var body_locked: bool = false
## Regard (radians, lacet déroulé) et corps (x : lacet déroulé, y : vitesse).
var gaze_yaw: float = 0.0
var gaze_pitch: float = 0.0
var body := Vector2.ZERO
## Rotation sur place en cours.
var turning: bool = false
## Vitesse du regard (rad/s), lissée.
var gaze_speed: float = 0.0
## Par os du profil : Vector2(angle, vitesse).
var yaw: Array[Vector2] = []
var pitch: Array[Vector2] = []

var _started: bool = false
var _twisted_time: float = 0.0


func _init(p: LookProfile) -> void:
	profile = p
	for b: LookBone in p.bones:
		yaw.append(Vector2.ZERO)
		pitch.append(Vector2.ZERO)


## Écart du regard par rapport au corps (radians, positif vers la gauche).
func offset() -> float:
	return gaze_yaw - body.x


## Pose tout de suite le corps dans l'axe du regard (première image, téléportation).
func reset(p_yaw: float, p_pitch: float) -> void:
	gaze_yaw = p_yaw
	gaze_pitch = p_pitch
	body = Vector2(p_yaw, 0.0)
	turning = false
	for i: int in yaw.size():
		yaw[i] = Vector2.ZERO
		pitch[i] = Vector2.ZERO
	_started = true


## p_yaw : lacet du regard dans le repère du parent du joueur ; state : CharacterAnimator.STATE_*.
func step(delta: float, p_yaw: float, p_pitch: float, speed: float, state: int) -> void:
	if not _started:
		reset(0.0 if body_locked else p_yaw, 0.0 if body_locked else p_pitch)
	if delta <= 0.0:
		return
	var from := Vector2(gaze_yaw, gaze_pitch)
	var to := Vector2(gaze_yaw + wrapf(p_yaw - gaze_yaw, -PI, PI), p_pitch)
	var n: int = maxi(ceili(delta / MAX_STEP - 0.01), 1)
	var h: float = delta / float(n)
	var velocity: float = (to - from).length() / delta
	for i: int in n:
		var g: Vector2 = from.lerp(to, float(i + 1) / float(n))
		gaze_yaw = g.x
		gaze_pitch = g.y
		gaze_speed = lerpf(velocity, gaze_speed, exp(-12.0 * h))
		_step_body(h, speed, state)
		_step_bones(h, state)
	# Plus d'un tour d'écart (souris très rapide) : on retire le tour entier.
	if absf(offset()) > TAU:
		gaze_yaw -= signf(offset()) * TAU


func _step_body(h: float, speed: float, state: int) -> void:
	if body_locked:
		return
	var p: LookProfile = profile
	var off: float = absf(offset())
	var air: bool = state == CharacterAnimator.STATE_JUMP or state == CharacterAnimator.STATE_FALL
	var moving: bool = air or speed > p.move_speed
	_twisted_time = _twisted_time + h if off > deg_to_rad(p.settle_angle) and not moving else 0.0
	if moving or off > deg_to_rad(p.turn_threshold) or _twisted_time > p.settle_delay:
		turning = true
	elif turning and off < deg_to_rad(p.turn_done) and absf(body.y) < 0.2:
		turning = false
	var before: float = body.x
	var goal: float = gaze_yaw if turning else body.x
	body = LookSpring.step(body, goal, p.move_smooth if moving else p.turn_smooth, h, deg_to_rad(p.turn_max_speed))
	# La tête reste sur le regard pendant que le corps tourne dessous.
	var tip: int = yaw.size() - 1
	if tip >= 0:
		var m: float = deg_to_rad(p.bones[tip].yaw_max)
		yaw[tip].x = clampf(yaw[tip].x - (body.x - before), -m, m)


func _step_bones(h: float, state: int) -> void:
	var spine: float = 1.0
	if state == CharacterAnimator.STATE_CROUCH:
		spine = profile.crouch_spine
	elif state != CharacterAnimator.STATE_MOVE:
		spine = profile.air_spine
	_share(h, yaw, offset(), false, 1.0)
	_share(h, pitch, gaze_pitch, true, spine)


## Répartit angle entre les os ; ce qu'un os ne peut pas prendre passe aux suivants.
func _share(h: float, states: Array[Vector2], angle: float, vertical: bool, spine: float) -> void:
	var left: float = angle
	var weight: float = 0.0
	for b: LookBone in profile.bones:
		weight += _weight(b, vertical, spine)
	var done: float = 0.0
	var fast: float = deg_to_rad(profile.bone_max_speed)
	for i: int in states.size():
		var b: LookBone = profile.bones[i]
		var lo: float = -deg_to_rad(b.down_max if vertical else b.yaw_max)
		var hi: float = deg_to_rad(b.up_max if vertical else b.yaw_max)
		var w: float = _weight(b, vertical, spine)
		var want: float = clampf(left * w / weight, lo, hi) if weight > 0.0001 else 0.0
		left -= want
		weight -= w
		if i == states.size() - 1:
			want = clampf(angle - done, lo, hi)
		states[i] = LookSpring.step(states[i], want, b.smooth, h, fast)
		# Un ressort lancé ne dépasse pas la butée.
		if states[i].x < lo or states[i].x > hi:
			states[i] = Vector2(clampf(states[i].x, lo, hi), 0.0)
		done += states[i].x


func _weight(b: LookBone, vertical: bool, spine: float) -> float:
	if not vertical:
		return b.yaw_share
	return b.pitch_share * (spine if b.spine else 1.0)
