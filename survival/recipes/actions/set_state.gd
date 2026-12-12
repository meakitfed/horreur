class_name SetStateAction
extends RecipeAction
## Écrit des valeurs dans l'état de la pile (ex. {"cooked": true}).

@export var values: Dictionary = {}


func apply(stack: ItemStack, _ctx: RecipeContext) -> ItemStack:
	for k: Variant in values:
		stack.state[k] = values[k]
	return stack
