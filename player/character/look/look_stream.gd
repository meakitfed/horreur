class_name LookStream
extends RefCounted
## Regard reçu du réseau : compact à l'envoi (16 bits par angle), rejoué avec un léger retard entre
## deux états reçus, donc sans à-coups, et par le plus court chemin à ±180°.

## Retard de lecture, en nombre d'envois (absorbe l'irrégularité du réseau).
const DELAY := 2.0
const STEPS := 65536.0

var yaw: float = 0.0
var pitch: float = 0.0

var _interval: float
var _clock: float = 0.0
## États en attente : instants, et (lacet déroulé, tangage).
var _times := PackedFloat64Array()
var _values := PackedVector2Array()


func _init(rate: float) -> void:
	_interval = 1.0 / rate


## Lacet et tangage en un entier signé de 32 bits (précision 0,006°).
static func pack(p_yaw: float, p_pitch: float) -> int:
	var y: int = roundi(wrapf(p_yaw, 0.0, TAU) / TAU * STEPS) & 0xFFFF
	var p: int = clampi(roundi((p_pitch / PI + 0.5) * (STEPS - 1.0)), 0, 0xFFFF)
	return ((y << 16) | p) - 0x80000000


static func unpack(v: int) -> Vector2:
	var u: int = v + 0x80000000
	var y: float = float((u >> 16) & 0xFFFF) / STEPS * TAU
	return Vector2(wrapf(y, -PI, PI), (float(u & 0xFFFF) / (STEPS - 1.0) - 0.5) * PI)


## Prend cet état tout de suite (premier état, téléportation).
func reset(p_yaw: float, p_pitch: float) -> void:
	yaw = p_yaw
	pitch = p_pitch
	_times = PackedFloat64Array([_clock])
	_values = PackedVector2Array([Vector2(p_yaw, p_pitch)])


func push(p_yaw: float, p_pitch: float) -> void:
	if _times.is_empty():
		reset(p_yaw, p_pitch)
		return
	if _clock - _interval * DELAY > _times[-1]:
		# À sec (silence, paquets perdus) : repart de ce qui est affiché, sans saut.
		_times = PackedFloat64Array([_clock - _interval * DELAY])
		_values = PackedVector2Array([Vector2(yaw, pitch)])
	var last: float = _times[-1]
	# Instant régulier (cadence d'envoi), ramené doucement vers l'instant d'arrivée.
	var regular: float = last + _interval * maxf(roundf((_clock - last) / _interval), 1.0)
	_times.append(maxf(minf(lerpf(regular, _clock, 0.1), _clock + _interval), last + 0.001))
	var prev: float = _values[-1].x
	_values.append(Vector2(prev + wrapf(p_yaw - prev, -PI, PI), p_pitch))


## Avance le temps et met à jour yaw / pitch.
func sample(delta: float) -> void:
	_clock += delta
	if _times.is_empty():
		return
	var t: float = _clock - _interval * DELAY
	while _times.size() > 2 and _times[1] <= t:
		_times.remove_at(0)
		_values.remove_at(0)
	var v: Vector2 = _values[0]
	if _times.size() > 1:
		v = v.lerp(_values[1], clampf((t - _times[0]) / (_times[1] - _times[0]), 0.0, 1.0))
	yaw = v.x
	pitch = v.y
