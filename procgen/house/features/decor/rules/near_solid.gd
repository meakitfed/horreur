class_name DecorNearSolidRule
extends PlacementRule
## Au sol, au pied d'un meuble (objet tombé d'une étagère, tiroir arraché devant la commode,
## livres au pied de la bibliothèque) : près du bord d'une empreinte solide de l'aire, ou de la
## référence si elle est donnée.

@export var gap: Vector2 = Vector2(0.03, 0.45)


func _init() -> void:
	attempts = 16


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	var r: Rect2
	if anchor != null and is_nan(anchor.base_y) and not anchor.mounted:
		r = anchor.foot
	else:
		if area.solids.is_empty():
			state["stop"] = true
			return null
		r = area.solids[rng.randi_range(0, area.solids.size() - 1)]
	var side: int = rng.randi_range(0, 3)
	var d: float = rng.randf_range(gap.x, gap.y) + maxf(size.x, size.z) * 0.5
	var p := Placement.new()
	match side:
		0:
			p.center = Vector2(rng.randf_range(r.position.x, r.end.x), r.position.y - d)
		1:
			p.center = Vector2(rng.randf_range(r.position.x, r.end.x), r.end.y + d)
		2:
			p.center = Vector2(r.position.x - d, rng.randf_range(r.position.y, r.end.y))
		_:
			p.center = Vector2(r.end.x + d, rng.randf_range(r.position.y, r.end.y))
	p.yaw = rng.randf_range(-PI, PI)
	return p
