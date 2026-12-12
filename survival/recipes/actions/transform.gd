class_name TransformAction
extends RecipeAction
## Change l'objet en un autre (même nombre), en gardant ou non son état.

@export var item: ItemDef
@export var keep_state: bool = false


func apply(stack: ItemStack, _ctx: RecipeContext) -> ItemStack:
	if item == null:
		return stack
	return ItemStack.new(item.id, stack.count, stack.state if keep_state else {})
