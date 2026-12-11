class_name OnFloorRule
extends PlacementRule
## Au sol, n'importe où dans l'aire (à margin des murs), orienté au hasard ou presque droit.

@export var margin: float = 0.4
@export var random_yaw: bool = true
## Sans random_yaw : écart d'orientation maximal.
@export var yaw_jitter: float = 0.3


func candidate(area: PlacementArea, _size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, _state: Dictionary) -> Placement:
	var r: Rect2 = area.inner
	var p := Placement.new()
	p.center = Vector2(rng.randf_range(r.position.x + margin, r.end.x - margin), rng.randf_range(r.position.y + margin, r.end.y - margin))
	p.yaw = rng.randf_range(-PI, PI) if random_yaw else rng.randf_range(-yaw_jitter, yaw_jitter)
	return p
