class_name ApplyEffectAction
extends EventAction
## Effet (id du registre) sur le joueur visé, ou sur tous les joueurs vivants (`everyone`).

@export var effect_id: StringName = &""
@export var stacks: int = 1
@export var everyone: bool = false


func run(ctx: DirectorContext, who: Node3D) -> void:
	var targets: Array[Node3D] = []
	if everyone:
		targets = ctx.players
	elif who != null:
		targets.append(who)
	for p: Node3D in targets:
		ctx.director.apply_effect(p, effect_id, stacks)
