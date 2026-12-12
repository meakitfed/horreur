class_name PlayerHasEffectCondition
extends EventCondition
## Le joueur visé porte un effet d'id ou de tag `effect` (ex. « ivresse », « maladie »).

@export var effect: StringName = &""


func test(ctx: DirectorContext, who: Node3D) -> bool:
	return who != null and effect != &"" and ctx.has_effect(who, effect)
