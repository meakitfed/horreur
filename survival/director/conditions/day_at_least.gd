class_name DayAtLeastCondition
extends EventCondition
## Jour de jeu >= `day` (pour un bonus de poids tardif ; le seuil dur est DirectorEvent.min_day).

@export var day: int = 2


func test(ctx: DirectorContext, _who: Node3D) -> bool:
	return ctx.day >= day
