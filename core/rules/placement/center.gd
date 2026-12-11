class_name CenterRule
extends PlacementRule
## Au centre de l'aire, dans le sens de sa longueur ; s'écarte un peu du centre à chaque essai.

## Écart maximal (fraction de la taille de l'aire) au dernier essai.
@export var spread: float = 0.25
@export var yaw_jitter: float = 0.2


func _init() -> void:
	attempts = 16


func candidate(area: PlacementArea, _size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		attempt: int, _state: Dictionary) -> Placement:
	var c: Vector2 = area.inner.get_center()
	var yaw: float = 0.0 if area.inner.size.x >= area.inner.size.y else PI * 0.5
	var jitter := Vector2(rng.randf_range(-spread, spread) * area.inner.size.x, rng.randf_range(-spread, spread) * area.inner.size.y)
	var p := Placement.new()
	p.center = c + jitter * (float(attempt) / float(attempts))
	p.yaw = yaw + rng.randf_range(-yaw_jitter, yaw_jitter)
	return p
