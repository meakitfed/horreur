class_name IsNightCondition
extends EventCondition
## Nuit (soleil couché : nuit et aube). Inversée (`negate`) : soleil levé.


func test(ctx: DirectorContext, _who: Node3D) -> bool:
	return ctx.is_night()
