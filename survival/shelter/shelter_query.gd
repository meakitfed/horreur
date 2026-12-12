class_name ShelterQuery
extends RefCounted
## Niveau de protection d'une position (pour le soleil, phase 5) :
## - DEHORS : hors de toute maison ;
## - SOUS_TOIT : dans une maison non validée, ou validée mais dont la porte d'entrée n'est pas
##   barricadée ;
## - ABRI : dans une maison sûre (tous les critères) dont la porte d'entrée est barricadée.
## Requête de jeu : SurvivalShelter.is_protected(joueur) ; ici, les fonctions pures.

enum Level { DEHORS, SOUS_TOIT, ABRI }
const LEVEL_NAMES: PackedStringArray = ["dehors", "sous un toit", "abri"]
## Marge sous le plancher le plus bas et au-dessus du plafond le plus haut (m).
const Y_MARGIN := 0.5


## La position globale est-elle dans la maison (emprise du rez-de-chaussée, entre le sol du
## niveau le plus bas et le plafond du plus haut) ?
static func contains(house: ProceduralHouse, global_pos: Vector3) -> bool:
	if house == null or not is_instance_valid(house) or house.ctx == null or house.plan == null:
		return false
	var plan: HousePlan = house.plan
	if plan.levels.is_empty():
		return false
	var p: Vector3 = house.to_local(global_pos)
	var bottom: float = plan.levels[0].floor_y - Y_MARGIN
	var last: FloorPlan = plan.levels[plan.levels.size() - 1]
	if p.y < bottom or p.y > last.floor_y + last.wall_height + Y_MARGIN:
		return false
	return plan.is_inside(Vector2(p.x, p.z))


## Niveau dans une maison donnée (null : dehors).
static func level_in(house: ProceduralHouse, report: ShelterReport, barricaded: bool) -> Level:
	if house == null:
		return Level.DEHORS
	if report != null and report.ok() and barricaded:
		return Level.ABRI
	return Level.SOUS_TOIT
