class_name OnSurfaceRule
extends PlacementRule
## Sur un plateau de l'aire (dessus de table, de commode... : area.surfaces), à margin du bord.
## Avec une référence, seulement sur les plateaux de cet objet (propriétaire = anchor_owner).

@export var margin: float = 0.03
@export var random_yaw: bool = true
## Propriétaire de plateau exigé (vide = tous).
@export var owner_filter: StringName = &""


func _init() -> void:
	attempts = 12


func candidate(area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	var ids: Array[int] = []
	for i: int in area.surfaces.size():
		var s: Rect2 = area.surfaces[i]
		if owner_filter != &"" and area.surface_owners[i] != owner_filter:
			continue
		if s.size.x >= size.x + margin * 2.0 and s.size.y >= size.z + margin * 2.0:
			ids.append(i)
	if ids.is_empty():
		state["stop"] = true
		return null
	var k: int = ids[rng.randi_range(0, ids.size() - 1)]
	var r: Rect2 = area.surfaces[k].grow(-margin)
	var p := Placement.new()
	p.yaw = rng.randf_range(-PI, PI) if random_yaw else rng.randf_range(-0.2, 0.2)
	var half: Vector3 = PlacementArea.rotated_size(size, p.basis()) * 0.5
	var lo := Vector2(r.position.x + half.x, r.position.y + half.z)
	var hi := Vector2(r.end.x - half.x, r.end.y - half.z)
	if lo.x > hi.x or lo.y > hi.y:
		return null
	p.center = Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
	p.base_y = area.surface_heights[k]
	return p
