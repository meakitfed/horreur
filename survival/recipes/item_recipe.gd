class_name ItemRecipe
extends Resource
## Interaction objet <-> objet (recipes/defs/<id>.tres + 1 ligne SurvivalRegistry.RECIPES) : on vise
## un outil posé (tool_tag) avec en main un objet compatible (target_tag) -> invite « [E] <prompt>
## <objet> » ; après seconds (÷ vitesse d'une source de chaleur), les actions s'appliquent à la
## pile en main (toute la pile).

@export var id: StringName = &""
## Verbe de l'invite (« Cuire »).
@export var prompt: String = ""
@export var tool_tag: StringName = &""
@export var target_tag: StringName = &""
## Clé d'état qui, vraie, signifie « déjà fait » (ex. "cooked") : la recette ne s'applique plus.
@export var done_state: String = ""
@export var seconds: float = 5.0
## Aussi faisable dans l'inventaire (Tab, « Combiner » : outil et objet dans le sac) ; sinon l'outil
## doit être posé au sol (X) et visé.
@export var in_inventory: bool = false
@export var actions: Array[RecipeAction] = []
## Geste pendant le travail sur un outil posé (HandActionLibrary).
@export var hand_action: StringName = &"cook"


func matches(tool: ItemStack, target: ItemStack) -> bool:
	var td: ItemDef = tool.def() if tool != null else null
	var d: ItemDef = target.def() if target != null else null
	if td == null or d == null or not td.has_tag(tool_tag) or not d.has_tag(target_tag):
		return false
	return done_state == "" or not bool(target.state.get(done_state, false))


## Durée avec cet outil (vitesse d'une source de chaleur).
func duration_with(tool: ItemStack) -> float:
	var td: ItemDef = tool.def() if tool != null else null
	var heat: HeatSourceComponent = td.component(HeatSourceComponent) as HeatSourceComponent if td != null else null
	return seconds / maxf(heat.speed, 0.01) if heat != null else seconds


## Applique les actions à une copie de la pile ; renvoie le résultat.
func apply(target: ItemStack, ctx: RecipeContext) -> ItemStack:
	var s: ItemStack = target.copy()
	for a: RecipeAction in actions:
		if a != null and s != null:
			s = a.apply(s, ctx)
	return s
