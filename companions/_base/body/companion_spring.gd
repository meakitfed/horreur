class_name CompanionSpring
extends RefCounted
## Ressort à amortissement critique (solution exacte : stable à toute durée d'image, sans dépassement
## quand la cible ne bouge pas).

var value: float = 0.0
var velocity: float = 0.0


## Avance vers target ; halflife : temps (s) pour parcourir à peu près la moitié du chemin.
func step(target: float, halflife: float, delta: float) -> float:
	var y: float = 1.6783 / maxf(halflife, 0.001)
	var j0: float = value - target
	var j1: float = velocity + j0 * y
	var e: float = exp(-y * delta)
	value = e * (j0 + j1 * delta) + target
	velocity = e * (velocity - j1 * y * delta)
	return value


func reset(v: float = 0.0) -> void:
	value = v
	velocity = 0.0
