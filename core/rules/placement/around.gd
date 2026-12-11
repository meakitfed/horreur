class_name AroundRule
extends PlacementRule
## Autour de l'objet de référence (chaises autour d'une table) : six places (deux par grand
## côté, une par bout), mélangées une fois ; chaque objet prend la suivante libre.

@export var gap: float = 0.32
## Chance qu'un objet soit renversé (et un peu écarté de sa place).
@export var topple_chance: float = 0.3


func _init() -> void:
	attempts = 6


func candidate(_area: PlacementArea, _size: Vector3, rng: RandomNumberGenerator, anchor: Placement,
		_attempt: int, state: Dictionary) -> Placement:
	if anchor == null:
		state["stop"] = true
		return null
	if not state.has("spots"):
		var sz: Vector3 = anchor.size
		var spots: Array[Vector3] = [
			Vector3(-sz.x * 0.25, sz.z * 0.5 + gap, PI), Vector3(sz.x * 0.25, sz.z * 0.5 + gap, PI),
			Vector3(-sz.x * 0.25, -sz.z * 0.5 - gap, 0.0), Vector3(sz.x * 0.25, -sz.z * 0.5 - gap, 0.0),
			Vector3(sz.x * 0.5 + gap - 0.02, 0.0, -PI * 0.5), Vector3(-sz.x * 0.5 - gap + 0.02, 0.0, PI * 0.5),
		]
		for i: int in range(spots.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: Vector3 = spots[i]
			spots[i] = spots[j]
			spots[j] = tmp
		state["spots"] = spots
		state["next"] = 0
	var list: Array[Vector3] = state["spots"]
	var k: int = state["next"]
	if k >= list.size():
		state["stop"] = true
		return null
	state["next"] = k + 1
	var spot: Vector3 = list[k]
	var p := Placement.new()
	p.center = anchor.center + Vector2(spot.x, spot.y).rotated(-anchor.yaw)
	p.yaw = anchor.yaw + spot.z + rng.randf_range(-0.25, 0.25)
	if rng.randf() < topple_chance:
		p.topple = LyingRule.topple_basis(rng.randi_range(0, 3))
		p.center += Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
	return p
