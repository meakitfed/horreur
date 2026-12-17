class_name LookAttention
extends RefCounted
## Coups d'œil : choisit de temps en temps un point proche du centre du regard (LookSource) et y
## pose les yeux un instant. La tête et le corps n'en savent rien : ils montrent toujours le vrai
## regard. L'écart est borné par LookProfile.glance_max.

const FAR := 100.0

var _p: LookProfile
var _eyes: LookEyeMotor
var _target := Vector3.ZERO
var _looking: bool = false
var _timer: float = 0.5


func _init(p: LookProfile, eyes: LookEyeMotor) -> void:
	_p = p
	_eyes = eyes


## eye : position des yeux ; gaze : repère du regard exact (avant = -Z) ; gaze_speed en rad/s.
func step(delta: float, eye: Vector3, gaze: Basis, gaze_speed: float, who: Node3D) -> void:
	_timer -= delta
	var calm: bool = gaze_speed < deg_to_rad(_p.glance_calm_speed)
	if _looking:
		var a: Vector2 = angles(eye, gaze, _target)
		if _timer > 0.0 and calm and a.length() <= deg_to_rad(_p.glance_max):
			_eyes.glance = a
			return
		_looking = false
		_eyes.glance = Vector2.ZERO
		_timer = _eyes.pick(_p.glance_rest)
	elif _timer <= 0.0:
		_timer = 0.25
		if calm and _choose(eye, gaze, who):
			_looking = true
			_timer = _eyes.pick(_p.glance_time)


func _choose(eye: Vector3, gaze: Basis, who: Node3D) -> bool:
	var limit: float = deg_to_rad(_p.glance_max)
	var best: LookSource = null
	var best_off: float = limit
	for s: LookSource in _p.sources:
		if best != null and s.priority < best.priority:
			continue
		for pt: Vector3 in s.points(eye, -gaze.z, who):
			var off: float = angles(eye, gaze, pt).length()
			if off <= limit and (best == null or s.priority > best.priority or off < best_off):
				best = s
				best_off = off
				_target = pt
	return best != null


## Écart (lacet, tangage) entre le regard et un point ; hors d'atteinte s'il est derrière.
static func angles(eye: Vector3, gaze: Basis, point: Vector3) -> Vector2:
	var v: Vector3 = gaze.inverse() * (point - eye)
	if v.z > -0.05:
		return Vector2(FAR, FAR)
	return Vector2(atan2(-v.x, -v.z), atan2(v.y, Vector2(v.x, v.z).length()))
