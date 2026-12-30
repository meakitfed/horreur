class_name CompanionFoodComponent
extends ItemComponent
## Aliment pour animal : ce qu'il vaut pour un compagnon. Sans ce composant, un aliment y vaut sa
## satiété (FoodComponent.nutrition).

## Étiquette d'un objet qu'on peut donner à manger (les pilules nourrissent, mais n'en sont pas).
const TAG := &"food"

@export var nutrition: float = 25.0


## Ce que vaut un exemplaire de cette pile pour un compagnon ; 0 : il n'en mange pas.
static func value_of(stack: ItemStack) -> float:
	var d: ItemDef = stack.def() if stack != null else null
	if d == null or not d.has_tag(TAG):
		return 0.0
	var special: CompanionFoodComponent = d.component(CompanionFoodComponent) as CompanionFoodComponent
	if special != null:
		return special.nutrition
	var food: FoodComponent = d.component(FoodComponent) as FoodComponent
	return food.nutrition if food != null else 0.0


## Vrai si l'aliment est cru (et pas encore cuit).
static func is_raw(stack: ItemStack) -> bool:
	var d: ItemDef = stack.def() if stack != null else null
	var food: FoodComponent = d.component(FoodComponent) as FoodComponent if d != null else null
	return food != null and food.raw and not bool(stack.state.get(FoodComponent.STATE_COOKED, false))
