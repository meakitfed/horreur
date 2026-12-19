class_name MineHatch
extends RefCounted
## Trappe d'une cave vers la mine, dans le repère de la maison (plan 2D = Vector2(x, z)).
## Décidée par l'étape underground (qui recalcule le plan de la maison), appliquée par la
## feature mine_hatch de la maison : trou dans le sol de la pièce du sous-sol et réservation.
## L'escalier lui-même (sous le sol) appartient au réseau souterrain.

## Trou dans le sol (repère de la maison).
var hole := Rect2()
## Dégagement réservé devant la trappe (palier, hors du trou).
var landing := Rect2()
## Pièce du sous-sol (HousePlan.Room.uid) et niveau (indice dans HousePlan.levels).
var room_uid: int = -1
var level: int = 0
## Direction de descente (unitaire, repère de la maison).
var dir := Vector2.ZERO
## Dessus du sol du sous-sol (y local de la maison).
var floor_y: float = 0.0
