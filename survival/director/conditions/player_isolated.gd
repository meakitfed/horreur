class_name PlayerIsolatedCondition
extends EventCondition
## Le joueur visé est excentré du groupe : son coéquipier vivant le plus proche est à plus de
## `distance` m ; avec `in_house`, il doit en plus être dans une maison. Seul en vie : jamais isolé
## (l'isolement se mesure par rapport à un groupe), sauf `solo_counts`.

@export var distance: float = 30.0
@export var in_house: bool = false
@export var solo_counts: bool = false


func test(ctx: DirectorContext, who: Node3D) -> bool:
	if who == null:
		return false
	if ctx.players.size() < 2 and not solo_counts:
		return false
	if in_house and ctx.house_of(who) == null:
		return false
	return ctx.group_distance(who) > distance
