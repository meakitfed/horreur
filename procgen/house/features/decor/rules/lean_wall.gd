class_name DecorLeanWallRule
extends PlacementRule
## Debout contre un mur, penché (balai, pelle, béquilles, tableau décroché) : le pied au sol à
## distance du mur, le haut appuyé contre lui. L'objet est vu de face (+Z vers la pièce), son
## épaisseur (z) contre le mur.

@export var angle: Vector2 = Vector2(0.1, 0.24)
## Près de la référence (même face, à distance u) si elle est donnée.
@export var near_anchor: float = 0.0


func _init() -> void:
	attempts = 16


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, _state: Dictionary) -> Placement:
	var s: int = rng.randi_range(0, 3)
	var rr: Vector2 = area.side_range(s)
	if rr.y - rr.x < size.x + 0.1:
		return null
	var u: float = rng.randf_range(rr.x + size.x * 0.5 + 0.05, rr.y - size.x * 0.5 - 0.05)
	if near_anchor > 0.0 and anchor != null and anchor.side >= 0:
		s = anchor.side
		rr = area.side_range(s)
		u = clampf(anchor.u + rng.randf_range(-near_anchor, near_anchor), rr.x + size.x * 0.5 + 0.05, rr.y - size.x * 0.5 - 0.05)
	var a: float = rng.randf_range(angle.x, angle.y)
	var p := Placement.new()
	p.side = s
	p.u = u
	p.yaw = PlacementArea.side_yaw(s)
	p.topple = Basis(Vector3.RIGHT, -a)
	var depth: float = size.y * sin(a) + size.z * cos(a)
	p.center = area.wall_point(s, u, depth * 0.5 + 0.012)
	return p
