class_name MonsterStutter
extends RefCounted
## Démarche hésitante d'un Monster en rôdant : il se fige net, puis repart d'un élan.
## Donne le facteur de vitesse du moment (1 = normal).

var _timer: float = 0.0
var _mult: float = 1.0


## Facteur de vitesse pour ce pas de temps ; sans effet en charge (move_speed > 4) ou sans saccade.
func factor(delta: float, move_speed: float, stutter: float, rng: RandomNumberGenerator) -> float:
	if move_speed > 4.0 or stutter <= 0.0:
		return 1.0
	_timer -= delta
	if _timer <= 0.0:
		var roll: float = rng.randf()
		if _mult >= 0.9 and roll < 0.35 * stutter:
			_mult = 0.0
			_timer = rng.randf_range(0.2, 0.7)
		elif _mult < 0.5:
			_mult = 1.8
			_timer = rng.randf_range(0.2, 0.4)
		else:
			_mult = rng.randf_range(0.8, 1.1)
			_timer = rng.randf_range(0.6, 1.8)
	return _mult
