class_name HouseSurface
extends RefCounted
## Plateau horizontal où poser de petits objets (dessus de table, de commode, d'étagère...),
## repère de la maison. Rempli par le mobilier, lu par le décor.

var level: int = 0
var room: int = -1
var rect := Rect2()
var y: float = 0.0
## Modèle du meuble porteur.
var owner: StringName
