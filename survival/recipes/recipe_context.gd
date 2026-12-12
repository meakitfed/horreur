class_name RecipeContext
extends RefCounted
## Contexte d'une recette en cours d'application (hôte) : outil utilisé, usure demandée.

const REGISTRY_PATH := "res://survival/survival_registry.gd"

## Pile de l'outil (posé au sol, ex. réchaud).
var tool: ItemStack
## Exemplaires de l'outil à consommer après la recette (ConsumeTool).
var tool_used: int = 0


func _init(p_tool: ItemStack = null) -> void:
	tool = p_tool


## Définition d'une maladie (registre chargé à l'exécution : pas de cycle de préchargement).
func disease(id: StringName) -> DiseaseDef:
	var registry: Script = load(REGISTRY_PATH)
	return registry.call(&"disease", id) as DiseaseDef
