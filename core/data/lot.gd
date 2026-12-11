class_name Lot
extends RefCounted
## Lot à bâtir : rectangle orienté, aplani à `height`. La façade (+Z local de la maison)
## regarde `front_dir()`, c'est-à-dire la rue ou la route qui dessert le lot.

var center := Vector2.ZERO ## (x, z) monde
var yaw: float = 0.0 ## rotation.y de la maison posée sur le lot
var half := Vector2(8.0, 7.0) ## demi-largeur (x local), demi-profondeur (z local)
var height: float = 0.0 ## hauteur du sol aplani
var settlement: int = -1
var house_seed: int = 0
## Emprise de la maison (repère local du lot), renseignée par l'étape des maisons.
var footprint := Rect2()


func front_dir() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


## Point devant la façade, là où arrive l'accès.
func frontage(extra: float = 3.0) -> Vector2:
	return center + front_dir() * (half.y + extra)


func to_local(p: Vector2) -> Vector2:
	var d: Vector2 = p - center
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)


func to_world(l: Vector2) -> Vector2:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return center + Vector2(l.x * c + l.y * s, -l.x * s + l.y * c)


## Distance d'un point au rectangle du lot (0 à l'intérieur).
func distance_outside(p: Vector2) -> float:
	var l: Vector2 = to_local(p)
	var dx: float = maxf(absf(l.x) - half.x, 0.0)
	var dz: float = maxf(absf(l.y) - half.y, 0.0)
	return sqrt(dx * dx + dz * dz)


func contains(p: Vector2, margin: float = 0.0) -> bool:
	var l: Vector2 = to_local(p)
	return absf(l.x) <= half.x + margin and absf(l.y) <= half.y + margin


## Boîte englobante monde (alignée sur les axes), agrandie de margin.
func bounds(margin: float = 0.0) -> Rect2:
	var r: float = half.length() + margin
	return Rect2(center - Vector2(r, r), Vector2(r, r) * 2.0)
