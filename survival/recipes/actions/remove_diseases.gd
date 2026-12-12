class_name RemoveDiseasesAction
extends RecipeAction
## Retire les maladies portées par la pile : seulement celles removed_by_cooking (cuisson), ou toutes.

@export var cooking_only: bool = true


func apply(stack: ItemStack, ctx: RecipeContext) -> ItemStack:
	var kept: Array[StringName] = []
	for id: StringName in FoodComponent.diseases_of(stack):
		var d: DiseaseDef = ctx.disease(id)
		if cooking_only and d != null and not d.removed_by_cooking:
			kept.append(id)
	if kept.is_empty():
		stack.state.erase(FoodComponent.STATE_DISEASES)
	else:
		stack.state[FoodComponent.STATE_DISEASES] = kept
	return stack
