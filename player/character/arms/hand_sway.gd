class_name HandSway
extends RefCounted
## Inertie des mains : elles traînent un peu quand le regard tourne et suivent les pas. Donne un
## décalage (repère du regard) et une petite rotation, ajoutés au port des objets.

var offset := Vector3.ZERO
var turn := Vector3.ZERO
var _drag := Vector3.ZERO
var _drag_speed := Vector3.ZERO
var _bob := Vector3.ZERO
var _prev := Basis.IDENTITY
var _known: bool = false


## look : repère du regard (monde) ; phase des pas (radians) ; vitesse horizontale (m/s).
func update(delta: float, look: Basis, phase: float, speed: float, crouching: bool, cfg: ArmTuning) -> void:
	delta = clampf(delta, 0.0001, 0.1)
	var rate := Vector3.ZERO
	if _known:
		var e: Vector3 = (_prev.inverse() * look).get_euler()
		rate = Vector3(e.y, -e.x, 0.0) / delta  # Vitesse du regard : vers la gauche, vers le bas.
	_prev = look
	_known = true
	var goal: Vector3 = (rate * cfg.sway_offset).limit_length(cfg.sway_max)
	# Ressort à amortissement critique (solution exacte : stable à toute cadence).
	var w: float = cfg.sway_stiffness
	var e0: Vector3 = _drag - goal
	var v: Vector3 = _drag_speed + e0 * w
	var decay: float = exp(-w * delta)
	_drag = goal + (e0 + v * delta) * decay
	_drag_speed = (_drag_speed - v * w * delta) * decay
	var amp: float = lerpf(cfg.bob_walk, cfg.bob_run, clampf(speed / cfg.run_speed, 0.0, 1.0)) * clampf(speed, 0.0, 1.0)
	if crouching:
		amp *= cfg.bob_crouch
	var bob := Vector3(sin(phase) * amp, -absf(cos(phase)) * amp, 0.0)
	_bob = _bob.lerp(bob, 1.0 - exp(-12.0 * delta))
	offset = _drag + _bob
	var k: float = cfg.sway_turn / maxf(cfg.sway_offset, 0.0001)
	turn = (Vector3(_drag.y, -_drag.x, -_drag.x * 0.5) * k).limit_length(cfg.sway_turn_max)
