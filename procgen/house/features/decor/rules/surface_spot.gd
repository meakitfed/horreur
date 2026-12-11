class_name DecorSurfaceSpotRule
extends PlacementRule
## Sur le plateau d'un meuble (area.surfaces) dont la hauteur au-dessus du sol est dans
## [min_height, max_height] ; de préférence vers le fond (côté mur), orienté comme le meuble à
## yaw_jitter près (ou au hasard). La hauteur exacte est mesurée ensuite (DecorJob.validate).

@export var min_height: float = 0.3
@export var max_height: float = 1.5
@export var margin: float = 0.02
## Chance de se mettre au fond du plateau (contre le mur).
@export_range(0.0, 1.0) var back_bias: float = 0.5
@export var random_yaw: bool = false
@export var yaw_jitter: float = 0.3


func _init() -> void:
	attempts = 14


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	var ids: Array[int] = []
	for i: int in area.surfaces.size():
		var s: Rect2 = area.surfaces[i]
		var h: float = area.surface_heights[i] - area.floor_y
		if h < min_height or h > max_height:
			continue
		if minf(s.size.x, s.size.y) >= minf(size.x, size.z) + margin * 2.0 and maxf(s.size.x, s.size.y) >= maxf(size.x, size.z) + margin * 2.0:
			ids.append(i)
	if ids.is_empty():
		state["stop"] = true
		return null
	var k: int = ids[rng.randi_range(0, ids.size() - 1)]
	var r: Rect2 = area.surfaces[k].grow(-margin)
	var back: int = back_side(area, r)
	var p := Placement.new()
	p.yaw = rng.randf_range(-PI, PI) if random_yaw else PlacementArea.side_yaw(back) + rng.randf_range(-yaw_jitter, yaw_jitter)
	var half: Vector3 = PlacementArea.rotated_size(size, Basis(Vector3.UP, p.yaw)) * 0.5
	var lo := Vector2(r.position.x + half.x, r.position.y + half.z)
	var hi := Vector2(r.end.x - half.x, r.end.y - half.z)
	if lo.x > hi.x or lo.y > hi.y:
		return null
	p.center = Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
	if rng.randf() < back_bias:
		match back:
			0:
				p.center.y = lo.y + rng.randf_range(0.0, 0.03)
			1:
				p.center.y = hi.y - rng.randf_range(0.0, 0.03)
			2:
				p.center.x = lo.x + rng.randf_range(0.0, 0.03)
			_:
				p.center.x = hi.x - rng.randf_range(0.0, 0.03)
		p.center = p.center.clamp(lo, hi)
	p.base_y = area.surface_heights[k]
	return p


## Face de l'aire la plus proche du plateau (le fond du meuble).
static func back_side(area: PlacementArea, r: Rect2) -> int:
	var d: Array[float] = [r.position.y - area.inner.position.y, area.inner.end.y - r.end.y,
			r.position.x - area.inner.position.x, area.inner.end.x - r.end.x]
	var best: int = 0
	for i: int in 4:
		if d[i] < d[best]:
			best = i
	return best
