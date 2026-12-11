class_name BesideRule
extends PlacementRule
## À côté de l'objet de référence, contre le même mur (tables de chevet de part et d'autre
## du lit). Les deux côtés sont mélangés une fois ; chaque objet prend le suivant.

@export var gap: float = 0.07


func _init() -> void:
	attempts = 1


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	if anchor == null or anchor.side < 0:
		state["stop"] = true
		return null
	if not state.has("sides"):
		var sides: Array[float] = [-1.0, 1.0]
		if rng.randf() < 0.5:
			sides.reverse()
		state["sides"] = sides
		state["next"] = 0
	var sides2: Array[float] = state["sides"]
	var k: int = state["next"]
	if k >= sides2.size():
		state["stop"] = true
		return null
	state["next"] = k + 1
	var u: float = anchor.u + sides2[k] * (anchor.size.x * 0.5 + gap + size.x * 0.5)
	return AgainstWallRule.at(area, size, anchor.side, u, rng.randf_range(-0.04, 0.04), 0.03)
