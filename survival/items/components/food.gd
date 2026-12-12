class_name FoodComponent
extends ItemComponent
## Aliment : rend de la satiété ; peut porter des maladies (tirées à sa création, stockées dans
## ItemStack.state["diseases"]) que le mangeur peut attraper. Cru : à cuire (recette « cuire »).

const STATE_DISEASES := "diseases"
const STATE_COOKED := "cooked"

## Satiété rendue en le mangeant.
@export var nutrition: float = 10.0
## Cru (à cuire sur une source de chaleur) ou prêt à manger.
@export var raw: bool = false
## Nom une fois cuit (vide : « <nom> (cuit) »).
@export var cooked_name: String = ""
## Maladies possibles et leur probabilité, tirées à la création.
@export var diseases: Array[DiseaseChance] = []


## Tire les maladies portées par cet aliment (toujours un tirage par maladie possible).
func init_state(stack: ItemStack, rng: RandomNumberGenerator) -> void:
	var carried: Array[StringName] = []
	for c: DiseaseChance in diseases:
		var roll: float = rng.randf()
		if c != null and c.disease != null and roll < c.chance:
			carried.append(c.disease.id)
	if not carried.is_empty():
		stack.state[STATE_DISEASES] = carried


func consumable() -> bool:
	return true


func on_consume(ctx: ConsumeContext) -> void:
	ctx.add_satiety(nutrition)
	for id: Variant in ctx.stack.state.get(STATE_DISEASES, []):
		ctx.expose(StringName(str(id)))


## Maladies portées par une pile.
static func diseases_of(stack: ItemStack) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: Variant in stack.state.get(STATE_DISEASES, []):
		out.append(StringName(str(id)))
	return out
