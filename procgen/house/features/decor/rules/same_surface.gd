class_name DecorSameSurfaceRule
extends PlacementRule
## À côté de l'objet de référence, sur le même plateau (tasse près de l'assiette, verre près de
## la bouteille) : à une distance de son bord tirée dans [gap.x, gap.y].

@export var gap: Vector2 = Vector2(0.01, 0.12)
@export var random_yaw: bool = true


func _init() -> void:
	attempts = 10


func candidate(_area: PlacementArea, size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	if anchor == null or is_nan(anchor.base_y):
		state["stop"] = true
		return null
	var a: float = rng.randf_range(-PI, PI)
	var d: float = maxf(anchor.size.x, anchor.size.z) * 0.5 + maxf(size.x, size.z) * 0.5 + rng.randf_range(gap.x, gap.y)
	var p := Placement.new()
	p.center = anchor.center + Vector2(cos(a), sin(a)) * d
	p.yaw = rng.randf_range(-PI, PI) if random_yaw else anchor.yaw + rng.randf_range(-0.3, 0.3)
	p.base_y = anchor.base_y
	return p
