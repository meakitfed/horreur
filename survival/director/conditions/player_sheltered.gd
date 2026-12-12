class_name PlayerShelteredCondition
extends EventCondition
## Le joueur visé est au moins à ce niveau de protection (ShelterQuery.Level : 0 DEHORS,
## 1 SOUS_TOIT, 2 ABRI = maison sûre barricadée).

@export var min_level: ShelterQuery.Level = ShelterQuery.Level.ABRI


func test(ctx: DirectorContext, who: Node3D) -> bool:
	return who != null and ctx.level_of(who) >= min_level
