class_name ItemDetails
extends RefCounted
## Texte de détail d'une pile pour l'inventaire (Tab) : nom, description, état visible (cru / cuit,
## usure d'une arme, maladies seulement si tuning.show_food_diseases) et ce qu'on peut en faire.

const RAW := "Cru"
const COOKED := "Cuit"
const WEAR := "Usure : %d / %d"
const DISEASES := "Porte : %s"
const CAN_USE := "Se consomme"
const CAN_BARRICADE := "Sert à barricader la porte d'entrée (de l'intérieur)"
const CAN_HEAT := "Source de chaleur : posez-la au sol pour cuire"
const WEAPON_MELEE := "Arme : clic gauche en main"
const WEAPON_THROW := "Arme de lancer : clic gauche en main"


## Titre (nom ×nombre).
static func title(stack: ItemStack) -> String:
	return stack.label() if stack != null else ""


## Lignes de détail (sans le titre).
static func lines(stack: ItemStack, tuning: SurvivalTuning) -> PackedStringArray:
	var out := PackedStringArray()
	var d: ItemDef = stack.def() if stack != null else null
	if d == null:
		return out
	if d.description != "":
		out.append(d.description)
	var food: FoodComponent = d.component(FoodComponent) as FoodComponent
	if food != null and food.raw:
		out.append(COOKED if bool(stack.state.get(FoodComponent.STATE_COOKED, false)) else RAW)
	if food != null and tuning != null and tuning.show_food_diseases:
		var ids: Array[StringName] = FoodComponent.diseases_of(stack)
		if not ids.is_empty():
			out.append(DISEASES % ", ".join(ids.map(func(i: StringName) -> String: return String(i))))
	var w: WeaponComponent = WeaponComponent.of(stack)
	if w != null:
		out.append(WEAPON_THROW if w.kind == WeaponComponent.Kind.THROW else WEAPON_MELEE)
		if w.durability > 0:
			out.append(WEAR % [WeaponComponent.wear_of(stack), w.durability])
	if SurvivalFood.is_consumable(d):
		out.append(CAN_USE)
	if d.component(BarricadeComponent) != null:
		out.append(CAN_BARRICADE)
	if d.component(HeatSourceComponent) != null:
		out.append(CAN_HEAT)
	return out
