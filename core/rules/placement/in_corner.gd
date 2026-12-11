class_name InCornerRule
extends PlacementRule
## Dans un coin : contre une face tirée au hasard, collé à l'un de ses deux bouts.

@export var gap: float = 0.03
## Écart entre le flanc de l'objet et le mur perpendiculaire.
@export var end_gap: float = 0.06


func _init() -> void:
	attempts = 12


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, _state: Dictionary) -> Placement:
	var s: int = rng.randi_range(0, 3)
	var rr: Vector2 = area.side_range(s)
	var half: float = size.x * 0.5 + end_gap
	var u: float = rr.x + half if rng.randf() < 0.5 else rr.y - half
	return AgainstWallRule.at(area, size, s, u, rng.randf_range(-0.04, 0.04), gap)
