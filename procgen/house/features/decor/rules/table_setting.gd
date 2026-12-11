class_name DecorTableSettingRule
extends PlacementRule
## Couvert sur une table (plateau assez grand, à hauteur de table) : près d'un bord, tourné vers
## le centre, comme une assiette devant une chaise.

@export var min_area: float = 0.35
@export var height: Vector2 = Vector2(0.55, 0.95)
@export var edge_inset: float = 0.05


func _init() -> void:
	attempts = 14


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	var ids: Array[int] = []
	for i: int in area.surfaces.size():
		var h: float = area.surface_heights[i] - area.floor_y
		if area.surfaces[i].get_area() >= min_area and h >= height.x and h <= height.y:
			ids.append(i)
	if ids.is_empty():
		state["stop"] = true
		return null
	var r: Rect2 = area.surfaces[ids[rng.randi_range(0, ids.size() - 1)]]
	var k: int = ids[0]
	for i: int in ids:
		if area.surfaces[i] == r:
			k = i
	var side: int = rng.randi_range(0, 3)
	var along_x: bool = side < 2
	var span: float = r.size.x if along_x else r.size.y
	var depth: float = edge_inset + size.z * 0.5
	if span < size.x + 0.1:
		return null
	var u: float = rng.randf_range((r.position.x if along_x else r.position.y) + size.x * 0.5 + 0.05,
			(r.end.x if along_x else r.end.y) - size.x * 0.5 - 0.05)
	var p := Placement.new()
	match side:
		0:
			p.center = Vector2(u, r.position.y + depth)
		1:
			p.center = Vector2(u, r.end.y - depth)
		2:
			p.center = Vector2(r.position.x + depth, u)
		_:
			p.center = Vector2(r.end.x - depth, u)
	p.yaw = PlacementArea.side_yaw(side) + rng.randf_range(-0.15, 0.15)
	p.base_y = area.surface_heights[k]
	return p
