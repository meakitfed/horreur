class_name LookEyeMotor
extends RefCounted
## Vie des yeux, sans nœud : clignements, micro-mouvements (petits sauts espacés, jamais de
## tremblement) et coups d'œil (décalage vers un élément proche du centre du regard).
## Aléatoire propre à chaque personnage, jamais le générateur global.

## Paupière : 0 ouverte, 1 fermée.
var blink: float = 0.0
## Décalage des yeux par rapport au regard (radians : x lacet, y tangage).
var shift := Vector2.ZERO
## Coup d'œil voulu (radians), posé par LookAttention.
var glance := Vector2.ZERO

var _p: LookProfile
var _rng := RandomNumberGenerator.new()
var _x := Vector2.ZERO
var _y := Vector2.ZERO
var _micro := Vector2.ZERO
var _micro_in: float = 0.5
var _blink_in: float = 1.0
var _blink_t: float = -1.0
var _since_blink: float = 0.0


func _init(p: LookProfile, rng_seed: int) -> void:
	_p = p
	_rng.seed = rng_seed
	_blink_in = pick(p.blink_interval)


## Tirage dans [between.x, between.y].
func pick(between: Vector2) -> float:
	return _rng.randf_range(between.x, between.y)


func step(delta: float, gaze_speed: float) -> void:
	var n: int = maxi(ceili(delta / LookMotor.MAX_STEP - 0.01), 1)
	for i: int in n:
		_step(delta / float(n), gaze_speed)
	shift = Vector2(_x.x, _y.x)


func _step(h: float, gaze_speed: float) -> void:
	_micro_in -= h
	if _micro_in <= 0.0:
		_micro_in = pick(_p.micro_interval)
		_micro = Vector2.from_angle(_rng.randf() * TAU) * deg_to_rad(_p.micro_angle) * _rng.randf()
	var want: Vector2 = glance + _micro
	_x = LookSpring.step(_x, want.x, _p.glance_smooth, h)
	_y = LookSpring.step(_y, want.y, _p.glance_smooth, h)
	if _blink_t >= 0.0:
		_blink_t += h
		var k: float = _blink_t / _p.blink_time
		# Se ferme vite, se rouvre plus lentement.
		blink = smoothstep(0.0, 0.35, k) * (1.0 - smoothstep(0.45, 1.0, k))
		if k >= 1.0:
			_blink_t = -1.0
			blink = 0.0
			_blink_in = pick(_p.blink_interval)
			_since_blink = 0.0
		return
	_blink_in -= h
	_since_blink += h
	# On cligne volontiers en tournant vite la tête, sans enchaîner les clignements.
	if _blink_in <= 0.0 or (gaze_speed > deg_to_rad(_p.blink_turn_speed) and _since_blink > _p.blink_interval.x * 0.5):
		_blink_t = 0.0
