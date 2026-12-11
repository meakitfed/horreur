class_name WallEyeLevelRule
extends PlacementRule
## Accroché au mur à hauteur d'yeux (miroir, tableau) : pas d'ouverture derrière, pas de meuble
## haut devant. Parfois de travers.

## Hauteur du centre au-dessus du sol (min, max).
@export var height: Vector2 = Vector2(1.45, 1.6)
@export var tilt_chance: float = 0.5
@export var max_tilt: float = 0.12


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, _state: Dictionary) -> Placement:
	var s: int = rng.randi_range(0, 3)
	var rr: Vector2 = area.side_range(s)
	if rr.y - rr.x < size.x + 0.04:
		return null
	var p := Placement.new()
	p.mounted = true
	p.side = s
	p.u = rng.randf_range(rr.x + size.x * 0.5 + 0.02, rr.y - size.x * 0.5 - 0.02)
	p.yaw = PlacementArea.side_yaw(s)
	p.center = area.wall_point(s, p.u, 0.004)
	p.tilt = rng.randf_range(-max_tilt, max_tilt) if rng.randf() < tilt_chance else 0.0
	p.mount_height = rng.randf_range(height.x, height.y)
	return p
