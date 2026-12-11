class_name TerrainBody
extends StaticBody3D
## Corps physique du sol. Le joueur lui demande la surface sous ses pieds (sons de pas)
## via surface_at() : la grille est remplie par l'étape terrain d'après les routes.

const SURFACES: Array[StringName] = [&"mud", &"mud", &"stone", &"stone"] ## 0 = hors route, puis 1 + RoadNetwork.Kind

var surface_grid := PackedByteArray()
var surface_res: int = 0
var surface_cell: float = 0.5
var surface_origin := Vector2.ZERO


func surface_at(world_point: Vector3) -> StringName:
	if surface_res == 0:
		return &"mud"
	var g: Vector2 = (Vector2(world_point.x, world_point.z) - surface_origin) / surface_cell
	var i: int = clampi(roundi(g.x), 0, surface_res - 1)
	var j: int = clampi(roundi(g.y), 0, surface_res - 1)
	return SURFACES[surface_grid[j * surface_res + i]]
