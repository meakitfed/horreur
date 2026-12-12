class_name ConsumeToolAction
extends RecipeAction
## Usure de l'outil : count exemplaires de la pile posée sont retirés après la recette.

@export var count: int = 1


func apply(stack: ItemStack, ctx: RecipeContext) -> ItemStack:
	ctx.tool_used += maxi(count, 0)
	return stack
