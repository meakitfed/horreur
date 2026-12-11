class_name SurfaceRegion
extends RefCounted
## Une surface horizontale ou un pan de toit, en rectangles de base moins des trous : sol d'une
## pièce, plafond d'une pièce, pan de toit. Les features de dégâts y ajoutent des trous avant la
## géométrie, qui ne maille (et ne fait entrer en collision) que rects().
## Sols et plafonds : rectangles dans le plan (x, z) de la maison, à la hauteur y.
## Pans de toit : x = position le long du faîtage, y = distance horizontale depuis le faîtage
## (0) vers l'égout (voir HouseContext.roof_point).

enum Kind { FLOOR, CEILING, ROOF }

var kind: int = Kind.FLOOR
var level: int = 0
## Pièce : uid dans la maison (HousePlan.Room.uid) ; -1 pour un toit.
var room_uid: int = -1
var y: float = 0.0
var base: Array[Rect2] = []
var holes: Array[Rect2] = []
## Matériau (null = celui de la palette) et surface des pas (sols).
var material: Material
var surface: StringName = &"wood"
## Exposé au ciel (trou de toit au-dessus) : matériau mouillable par la météo.
var exposed: bool = false
## Pans de toit : bloc (indice dans HousePlan.roofs) et côté (-1 / +1) ; demi-largeur et
## débord d'égout (distance max = half + eave).
var roof_block: int = -1
var roof_side: float = 0.0
var half: float = 0.0
var eave: float = 0.0

var _cache: Array[Rect2] = []
var _dirty: bool = true


func add_hole(r: Rect2) -> void:
	holes.append(r)
	_dirty = true


## Rectangles pleins (base moins les trous).
func rects() -> Array[Rect2]:
	if _dirty:
		_cache = RectOps.subtract_all(base, holes)
		_dirty = false
	return _cache


func has_point(p: Vector2) -> bool:
	return RectOps.has_point(rects(), p)


func bounds() -> Rect2:
	var out := Rect2()
	for i: int in base.size():
		out = base[i] if i == 0 else out.merge(base[i])
	return out
