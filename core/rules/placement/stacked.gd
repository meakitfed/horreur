class_name StackedRule
extends PlacementRule
## Posé sur l'objet de référence (caisse sur une caisse), un peu décalé et de travers.

@export var jitter: float = 0.06
@export var yaw_jitter: float = 0.25


func _init() -> void:
	attempts = 1


func candidate(_area: PlacementArea, _size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	if anchor == null:
		state["stop"] = true
		return null
	var p := Placement.new()
	p.yaw = anchor.yaw + rng.randf_range(-yaw_jitter, yaw_jitter)
	p.center = anchor.center + Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter))
	p.base_y = anchor.top_y
	return p
