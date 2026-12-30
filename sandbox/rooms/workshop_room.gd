extends SandboxRoom
## Recettes (outil et ingrédients), barricades, et une maison type dans la cour : porte, interrupteurs, abri.

const BARRICADE_TAG := &"barricade"
## Du fond de la salle à la façade (m).
const YARD := 5.0
## Part de chaque image donnée à la construction de la maison (ms).
const BUILD_BUDGET_MS := 40.0

var house: ProceduralHouse


func id() -> StringName:
	return &"atelier"


func title() -> String:
	return "Atelier"


func side() -> HallSide:
	return HallSide.SOUTH


func room_size() -> Vector2:
	return Vector2(maxf(maxf(_width(recipe_items()), _width(barricade_items())) * 2.0 + 4.0, 11.0), 6.0)


func has_back_wall() -> bool:
	return false


## Outils et ingrédients de toutes les recettes du jeu.
static func recipe_items() -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	for d: ItemDef in SurvivalRegistry.ITEMS:
		for r: ItemRecipe in SurvivalRegistry.RECIPES:
			if not out.has(d) and (d.has_tag(r.tool_tag) or d.has_tag(r.target_tag)):
				out.append(d)
	return out


static func barricade_items() -> Array[ItemDef]:
	return SurvivalRegistry.ITEMS.filter(func(d: ItemDef) -> bool: return d.has_tag(BARRICADE_TAG))


func build() -> void:
	table(_cooking_at(), _width(recipe_items()))
	table(_barricade_at(), _width(barricade_items()))
	house = ProceduralHouse.new()
	house.name = "House_%d" % tuning.house_seed
	house.build_on_ready = false
	house.house_seed = tuning.house_seed
	sandbox.site.add_child(house)
	await house.rebuild_async(func() -> void: await get_tree().process_frame, BUILD_BUDGET_MS)
	# La porte d'entrée est sur la façade +Z : tournée vers la salle.
	house.global_transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -size.y - YARD - house.plan.bounds().end.y))


func populate() -> void:
	shelve(recipe_items(), _cooking_at(), "recette")
	shelve(barricade_items(), _barricade_at(), "barricade")
	kit.label(self, "CUISSON\nPose l'outil au sol (X), prends l'aliment, vise l'outil : E", _cooking_at() + Vector3(0.0, 1.65, -0.2), 0.11, 3.6)
	kit.label(self, "BARRICADE\nPlanches en main, vise une fenêtre ou la porte de la maison", _barricade_at() + Vector3(0.0, 1.65, -0.2), 0.11, 3.6)


func _width(defs: Array[ItemDef]) -> float:
	return defs.size() * tuning.item_spacing + 0.1


func _cooking_at() -> Vector3:
	return Vector3(-size.x * 0.25 - 0.6, 0.0, -size.y + 1.0)


func _barricade_at() -> Vector3:
	return Vector3(size.x * 0.25 + 0.6, 0.0, -size.y + 1.0)
