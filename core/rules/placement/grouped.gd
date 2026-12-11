class_name GroupedRule
extends PlacementRule
## Groupé près de l'objet de référence (bouteilles au pied d'un meuble, seaux ensemble) :
## à une distance de son bord tirée dans [radius.x, radius.y], orientation au hasard.

@export var radius: Vector2 = Vector2(0.05, 0.6)


func candidate(_area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	if anchor == null:
		state["stop"] = true
		return null
	var a: float = rng.randf_range(-PI, PI)
	var d: float = maxf(anchor.size.x, anchor.size.z) * 0.5 + maxf(size.x, size.z) * 0.5 + rng.randf_range(radius.x, radius.y)
	var p := Placement.new()
	p.center = anchor.center + Vector2(cos(a), sin(a)) * d
	p.yaw = rng.randf_range(-PI, PI)
	return p
