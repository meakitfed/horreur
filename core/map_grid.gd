class_name MapGrid
extends RefCounted
## Grille carrée de flottants posée sur la carte (x, z), centrée sur l'origine.
## Échantillon (i, j) = point monde (origin.x + i * cell, origin.y + j * cell).
## Sert à la hauteur, aux poids de biomes et à tout champ scalaire partagé.

var size: float ## côté de la carte, en mètres
var cell: float ## pas entre deux échantillons
var res: int ## échantillons par côté
var origin: Vector2 ## coin (-x, -z) de la carte
var data := PackedFloat32Array()


func _init(p_size: float, p_cell: float, fill: float = 0.0) -> void:
	size = p_size
	cell = p_cell
	res = int(round(size / cell)) + 1
	origin = Vector2(-size * 0.5, -size * 0.5)
	data.resize(res * res)
	data.fill(fill)


func index(i: int, j: int) -> int:
	return j * res + i


func at(i: int, j: int) -> float:
	return data[clampi(j, 0, res - 1) * res + clampi(i, 0, res - 1)]


func world_of(i: int, j: int) -> Vector2:
	return origin + Vector2(i, j) * cell


## Coordonnées d'échantillon (fractionnaires) d'un point monde.
func grid_of(p: Vector2) -> Vector2:
	return (p - origin) / cell


func contains(p: Vector2, margin: float = 0.0) -> bool:
	var h: float = size * 0.5 - margin
	return absf(p.x) <= h and absf(p.y) <= h


## Valeur interpolée (bilinéaire) en un point monde ; bornée aux bords.
func sample(p: Vector2) -> float:
	var g: Vector2 = grid_of(p)
	var gx: float = clampf(g.x, 0.0, res - 1.001)
	var gy: float = clampf(g.y, 0.0, res - 1.001)
	var i: int = int(gx)
	var j: int = int(gy)
	var fx: float = gx - i
	var fy: float = gy - j
	var k: int = j * res + i
	var a: float = lerpf(data[k], data[k + 1], fx)
	var b: float = lerpf(data[k + res], data[k + res + 1], fx)
	return lerpf(a, b, fy)


## Rectangle d'indices [i0, i1] x [j0, j1] couvrant un rectangle monde, borné à la grille.
func index_rect(r: Rect2) -> Rect2i:
	var a: Vector2 = grid_of(r.position)
	var b: Vector2 = grid_of(r.end)
	var i0: int = clampi(int(floor(a.x)), 0, res - 1)
	var j0: int = clampi(int(floor(a.y)), 0, res - 1)
	var i1: int = clampi(int(ceil(b.x)), 0, res - 1)
	var j1: int = clampi(int(ceil(b.y)), 0, res - 1)
	return Rect2i(i0, j0, i1 - i0, j1 - j0)
