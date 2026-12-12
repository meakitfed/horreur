class_name RecipeAction
extends Resource
## Action d'une recette (ItemRecipe.actions), appliquée dans l'ordre chez l'hôte à la pile ciblée.
## Nouvelle action : recipes/actions/<nom>.gd (extends RecipeAction), référencée dans un .tres.


## Transforme la pile (en place ou en en renvoyant une nouvelle) ; renvoie la pile résultante.
func apply(stack: ItemStack, _ctx: RecipeContext) -> ItemStack:
	return stack
