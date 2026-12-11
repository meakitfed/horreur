class_name AgainstWallRule
extends PlacementRule
## Contre un mur, dos au mur, face vers la pièce. La face est tirée au hasard, ou la plus longue
## sans ouverture (tirée une fois), ou celle de l'objet de référence.

enum SideMode { ANY, LONGEST_FREE, ANCHOR_SIDE }

@export var side_mode: SideMode = SideMode.ANY
## Jeu entre le dos de l'objet et le mur.
@export var gap: float = 0.03
@export var yaw_jitter: float = 0.04


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		attempt: int, state: Dictionary) -> Placement:
	if attempt == 0 and side_mode == SideMode.LONGEST_FREE:
		state["side"] = area.longest_free_side(rng)
	var s: int = 0
	match side_mode:
		SideMode.LONGEST_FREE:
			s = state["side"]
		SideMode.ANCHOR_SIDE:
			if anchor == null or anchor.side < 0:
				state["stop"] = true
				return null
			s = anchor.side
		_:
			s = rng.randi_range(0, 3)
	var rr: Vector2 = area.side_range(s)
	if rr.y - rr.x < size.x + 0.04:
		return null
	var u: float = rng.randf_range(rr.x + size.x * 0.5 + 0.02, rr.y - size.x * 0.5 - 0.02)
	return at(area, size, s, u, rng.randf_range(-yaw_jitter, yaw_jitter), gap)


## Pose contre la face side, à la position u.
static func at(area: PlacementArea, size: Vector3, side: int, u: float, jitter: float, p_gap: float) -> Placement:
	var p := Placement.new()
	p.side = side
	p.u = u
	p.yaw = PlacementArea.side_yaw(side) + jitter
	p.center = area.wall_point(side, u, size.z * 0.5 + p_gap)
	return p
