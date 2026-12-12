class_name CureComponent
extends ItemComponent
## Remède : guérit les maladies en cours dont DiseaseDef.cured_by_tags contient l'un de ces tags.

@export var cures: Array[StringName] = []


func consumable() -> bool:
	return true


func on_consume(ctx: ConsumeContext) -> void:
	ctx.cure(cures)
