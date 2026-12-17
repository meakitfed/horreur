class_name Damp
extends RefCounted
## Amortissements indépendants du nombre d'images par seconde. Un ressort est un Vector2
## (x : valeur, y : vitesse), rangé chez l'appelant.


## Ressort critique (sans rebond) vers target ; omega : raideur (1/s, ~ 4 / temps de réponse).
static func spring(s: Vector2, target: float, omega: float, dt: float) -> Vector2:
	var d: float = s.x - target
	var e: float = exp(-omega * dt)
	var c: float = (s.y + omega * d) * dt
	return Vector2(target + (d + c) * e, (s.y - omega * c) * e)


## Part restante d'un écart après dt.
static func decay(rate: float, dt: float) -> float:
	return exp(-rate * dt)
