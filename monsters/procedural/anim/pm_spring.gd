class_name PMSpring
extends RefCounted
## Ressort amorti critique (Euler implicite : stable quel que soit le pas de temps). Suit une cible
## avec retard, sans dépasser ni osciller. Remplace les bruits sinusoïdaux de l'animation.
## Une instance par valeur suivie ; PMSpring.Bank range plusieurs ressorts par clé (os, tête...).

var x: Vector3 = Vector3.ZERO
var v: Vector3 = Vector3.ZERO
var ready: bool = false


## Avance le ressort vers target (raideur omega en rad/s) et renvoie la valeur suivie.
## Premier appel (ou dt nul avant tout appel) : se cale directement sur la cible.
func follow(target: Vector3, omega: float, dt: float) -> Vector3:
	if not ready:
		x = target
		v = Vector3.ZERO
		ready = true
		return x
	if dt <= 0.0:
		return x
	var oo: float = omega * omega
	var det: float = 1.0 + 2.0 * omega * dt + oo * dt * dt
	v = (v - (x - target) * (oo * dt)) / det
	x += v * dt
	return x


## Version scalaire sans état : (valeur, vitesse) -> (valeur, vitesse) après dt.
static func damp(value: float, speed: float, target: float, omega: float, dt: float) -> Vector2:
	if dt <= 0.0:
		return Vector2(value, speed)
	var oo: float = omega * omega
	var det: float = 1.0 + 2.0 * omega * dt + oo * dt * dt
	var nv: float = (speed - (value - target) * oo * dt) / det
	return Vector2(value + nv * dt, nv)


## Ressorts rangés par clé entière (index d'os en général).
class Bank:
	var _springs: Dictionary = {}

	func follow(key: int, target: Vector3, omega: float, dt: float) -> Vector3:
		var s: PMSpring = _springs.get(key, null) as PMSpring
		if s == null:
			s = PMSpring.new()
			_springs[key] = s
		return s.follow(target, omega, dt)

	## Oublie tout (téléportation, retournement au plafond) : prochain appel recalé sur la cible.
	func reset() -> void:
		_springs.clear()
