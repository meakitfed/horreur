class_name BodyMotor
extends RefCounted
## Élan et vie du corps, par ressorts amortis : inclinaison aux départs, arrêts et virages, flexion à
## la réception d'une chute, respiration (plus ample et rapide après une course), report de poids au
## repos. Donne un décalage du bassin (offset, repère du squelette) et deux rotations.

var settings: LocomotionSettings
var offset := Vector3.ZERO
## Rotation du bassin, puis du torse (respiration).
var tilt := Basis.IDENTITY
var breath: float = 0.0
## Essoufflement (0..1) : déduit localement des courses, ou imposé (endurance connue).
var exertion: float = 0.0

var _pitch := Vector2.ZERO
var _roll := Vector2.ZERO
var _dip := Vector2.ZERO
var _rest := Vector2.ZERO
var _breath_phase: float = 0.0
var _sway_time: float = 0.0


func _init(p_settings: LocomotionSettings, p_seed: int = 0) -> void:
	settings = p_settings
	_sway_time = float(absi(p_seed) % 97)
	_breath_phase = float(absi(p_seed) % 13)


## Réception à fall_speed m/s : flexion d'autant plus profonde que la chute est rapide.
func land(fall_speed: float) -> void:
	var dip: float = minf(fall_speed * settings.land_dip, settings.land_dip_max)
	# Vitesse initiale qui mène un ressort critique à -dip.
	_dip.y -= dip * settings.land_stiffness * exp(1.0)


## motor : allure ; turn : vitesse de rotation du corps (rad/s, vers la gauche) ; run_speed (m/s).
func step(dt: float, motor: GaitMotor, turn: float, run_speed: float) -> void:
	var speed: float = motor.velocity.length()
	var run: float = clampf(speed / run_speed, 0.0, 1.2)
	var effort: float = 1.0 if run > 0.8 and motor.grounded > 0.5 else 0.0
	exertion = move_toward(exertion, effort, dt / (settings.exert_time if effort > exertion else settings.recover_time))
	var side: float = motor.accel.x + turn * motor.velocity.y
	var front: float = motor.accel.y - turn * motor.velocity.x
	var most: float = settings.lean_max
	var pitch: float = clampf(front * settings.lean_per_accel, -most, most) + settings.run_lean * run * run * signf(motor.velocity.y)
	var ground: float = motor.grounded
	_pitch = Damp.spring(_pitch, pitch * ground, settings.lean_stiffness, dt)
	_roll = Damp.spring(_roll, clampf(side * settings.lean_per_accel, -most, most) * ground, settings.lean_stiffness, dt)
	_dip = Damp.spring(_dip, 0.0, settings.land_stiffness, dt)
	_rest = Damp.spring(_rest, 0.0 if motor.moving or ground < 0.9 else 1.0, 2.5, dt)
	# Report de poids : deux sinus de périodes sans rapport simple, jamais deux fois pareil.
	_sway_time += dt
	var w: float = TAU * _sway_time / settings.sway_period
	var sway: float = (sin(w) * 0.7 + sin(w * 0.437 + 1.3) * 0.3) * _rest.x
	offset = Vector3(sway * settings.sway, _dip.x - absf(sway) * 0.004, 0.0)
	tilt = Basis(Vector3.RIGHT, deg_to_rad(_pitch.x)) * Basis(Vector3.BACK, deg_to_rad(-_roll.x - sway * settings.sway_roll))
	_breath_phase = fposmod(_breath_phase + dt * lerpf(settings.breath_rate.x, settings.breath_rate.y, exertion), 1.0)
	breath = deg_to_rad(lerpf(settings.breath_angle.x, settings.breath_angle.y, exertion)) * sin(TAU * _breath_phase)
