class_name ItemStack
extends RefCounted
## Une pile d'objets : id (ItemDef), nombre et état propre (ex. {cooked = true, diseases = [...]}).
## Deux piles ne se fusionnent que si leurs états sont égaux.

## Registre chargé à l'exécution : une référence statique à SurvivalRegistry ferait un cycle
## (ses preload de .tres d'objets dépendent de ce script via ItemComponent).
const REGISTRY_PATH := "res://survival/survival_registry.gd"

var id: StringName = &""
var count: int = 1
var state: Dictionary = {}


func _init(p_id: StringName = &"", p_count: int = 1, p_state: Dictionary = {}) -> void:
	id = p_id
	count = p_count
	state = p_state


func def() -> ItemDef:
	var registry: Script = load(REGISTRY_PATH)
	return registry.call(&"item", id) as ItemDef


func max_stack() -> int:
	var d: ItemDef = def()
	return maxi(d.max_stack, 1) if d != null else 1


func can_merge(other: ItemStack) -> bool:
	return other != null and other.id == id and state.recursive_equal(other.state, 8)


func copy() -> ItemStack:
	return ItemStack.new(id, count, state.duplicate(true))


## Nom affiché (« Conserve ×3 », « Viande cuite »). Les maladies portées ne se voient pas.
func label() -> String:
	var d: ItemDef = def()
	var n: String = d.name if d != null else String(id)
	if bool(state.get(FoodComponent.STATE_COOKED, false)):
		var food: FoodComponent = d.component(FoodComponent) as FoodComponent if d != null else null
		n = food.cooked_name if food != null and food.cooked_name != "" else "%s (cuit)" % n
	return n if count <= 1 else "%s ×%d" % [n, count]


## Forme réseau : [id, count, state].
func to_array() -> Array:
	return [id, count, state]


static func from_array(a: Array) -> ItemStack:
	if a.size() < 3:
		return null
	return ItemStack.new(StringName(a[0]), int(a[1]), a[2] as Dictionary)
