class_name LootSpot
extends RefCounted
## Un emplacement où un autre module (la survie) peut poser un objet ; repère de la maison.
## Publié par LootSpotsFeature (ctx.data(LootSpotsFeature.KEY) : Array[LootSpot]), sans rien
## savoir des objets : index stable (ordre du plan, même graine -> mêmes emplacements).

## Sol d'une pièce, ou dessus d'un meuble.
const FLOOR := &"floor"
const FURNITURE := &"furniture"

## Indice dans la liste publiée (adresse stable « <graine de la maison>:<index> »).
var index: int = 0
var level: int = 0
## Pièce : id dans le niveau, et son type (HousePlan.RoomType).
var room: int = -1
var room_type: int = HousePlan.RoomType.BEDROOM
var surface: StringName = FLOOR
## Point d'appui (base de l'objet), repère de la maison.
var position := Vector3.ZERO
var yaw: float = 0.0
## Demi-largeur libre autour du point (m).
var half_size: float = 0.2
## Hauteur libre au-dessus du point (m).
var height: float = 0.4


## Boîte libre de l'emplacement (repère de la maison).
func box() -> AABB:
	return AABB(position - Vector3(half_size, 0.0, half_size), Vector3(half_size * 2.0, height, half_size * 2.0))
