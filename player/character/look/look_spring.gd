class_name LookSpring
extends RefCounted
## Ressort à amortissement critique, solution exacte : même trajectoire quel que soit le nombre
## d'images par seconde. L'état tient dans un Vector2 : x = valeur, y = vitesse.


## Avance state vers target en h secondes ; smooth : temps de réponse (s) ; max_speed : vitesse
## visée au plus (unités/s, 0 = sans limite).
static func step(state: Vector2, target: float, smooth: float, h: float, max_speed: float = 0.0) -> Vector2:
	var t: float = maxf(smooth, 0.0001)
	var omega: float = 2.0 / t
	var x: float = state.x - target
	if max_speed > 0.0:
		x = clampf(x, -max_speed * t, max_speed * t)
	var goal: float = state.x - x
	var temp: float = (state.y + omega * x) * h
	var decay: float = exp(-omega * h)
	return Vector2(goal + (x + temp) * decay, (state.y - omega * temp) * decay)
