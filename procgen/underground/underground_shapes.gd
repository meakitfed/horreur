class_name UndergroundShapes
extends RefCounted
## Volumes pleins (boîtes extrudées) des parties construites en planches : escaliers des caves
## (UndergroundStairShapes), cadres de portail, morceaux provisoires. Les galeries elles-mêmes
## sont un champ de distance (UndergroundField). Sol nominal d'une case (pente comprise).

## Épaisseurs (m) : murs, sol, plafond.
const WALL_T := 0.3
const FLOOR_T := 0.4
const CEIL_T := 0.3
## Hauteur au-dessus du sol en deçà de laquelle un point compte comme « dans une galerie » (m).
const ENV_H := 3.8

## Rôles des volumes.
const FLOOR := &"floor"
const CEIL_ARM := &"ceil_arm"
const CAP := &"cap"
const ARM := &"arm_wall"


class Solid:
	## 8 coins : 4 du bas puis 4 du haut, dans le même ordre (repère du réseau).
	var pts := PackedVector3Array()
	var role: StringName
	## Boîte alignée (case plate) : collision en BoxShape3D.
	var box: bool = true


var net: UndergroundNetwork


func _init(p_net: UndergroundNetwork) -> void:
	net = p_net


## Hauteur du sol nominal (y monde) au point q du repère de la case (sans éboulis).
func floor_at(c: UndergroundNetwork.Cell, q: Vector2) -> float:
	var y: float = net.level_y(c.level)
	if c.rise_dir < 0:
		return y
	var t: float = q.dot(Vector2(UndergroundNetwork.DIRS[c.rise_dir])) / net.cell + 0.5
	return y + c.rise * t
