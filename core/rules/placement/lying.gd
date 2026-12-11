class_name LyingRule
extends PlacementRule
## Renversé ou couché au sol (chaise tombée, roue à plat), n'importe où, orientation au hasard.

## Basculement : -1 = tiré au hasard (une fois) parmi les quatre, sinon 0 sur le dos,
## 1 face contre terre, 2 et 3 sur un côté.
@export_range(-1, 3) var topple: int = -1
@export var margin: float = 0.5


func candidate(area: PlacementArea, _size: Vector3, rng: RandomNumberGenerator, _anchor: Placement,
		attempt: int, state: Dictionary) -> Placement:
	if attempt == 0:
		state["topple"] = topple_basis(rng.randi_range(0, 3) if topple < 0 else topple)
	var r: Rect2 = area.inner
	var p := Placement.new()
	p.center = Vector2(rng.randf_range(r.position.x + margin, r.end.x - margin), rng.randf_range(r.position.y + margin, r.end.y - margin))
	p.yaw = rng.randf_range(-PI, PI)
	p.topple = state["topple"]
	return p


static func topple_basis(k: int) -> Basis:
	match k:
		0:
			return Basis(Vector3.RIGHT, -PI * 0.5) # sur le dos
		1:
			return Basis(Vector3.RIGHT, PI * 0.5) # face contre terre
		2:
			return Basis(Vector3.BACK, PI * 0.5) # sur le côté
	return Basis(Vector3.BACK, -PI * 0.5)
