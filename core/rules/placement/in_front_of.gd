class_name InFrontOfRule
extends PlacementRule
## Devant l'objet de référence (table basse devant le canapé), à gap de sa face avant.

@export var gap: float = 0.45
@export var yaw_jitter: float = 0.12


func _init() -> void:
	attempts = 1


func candidate(_area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	if anchor == null:
		state["stop"] = true
		return null
	var p := Placement.new()
	p.center = anchor.center + anchor.forward() * (anchor.size.z * 0.5 + gap + size.z * 0.5)
	p.yaw = anchor.yaw + rng.randf_range(-yaw_jitter, yaw_jitter)
	return p
