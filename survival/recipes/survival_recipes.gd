class_name SurvivalRecipes
extends Node
## Recettes (nœud « Recipes » de SurvivalGame) : viser un outil posé (réchaud) avec un objet
## compatible en main -> invite « [E] Cuire <objet> » (SurvivalItems.verb_providers) -> demande
## craft [clé de l'outil, emplacement] -> l'hôte vérifie, attend la durée (interrompue si le joueur
## change d'objet en main, s'éloigne ou si l'outil disparaît), puis applique ItemRecipe.actions.

const NODE_NAME := &"Recipes"
const MSG_FAR := "Trop loin"
const MSG_STOP := "Interrompu"
const MSG_START := "%s… (%d s)"
const MSG_DONE := "%s : terminé"

## Hôte : une recette vient d'être appliquée (pile résultante dans l'emplacement).
signal crafted(peer: int, recipe: ItemRecipe, stack: ItemStack)

var game: SurvivalGame
## Hôte : travail en cours par pair : { recipe, key, slot, stack (pile visée), left (s) }.
var jobs: Dictionary[int, Dictionary] = {}


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	game.sync.on_request(&"craft", _on_craft)
	game.items.verb_providers.append(_verb)


## Première recette applicable à cet outil et à cette pile (null sinon).
static func recipe_for(tool: ItemStack, target: ItemStack) -> ItemRecipe:
	for r: ItemRecipe in SurvivalRegistry.RECIPES:
		if r.matches(tool, target):
			return r
	return null


func _verb(tool: ItemStack, held: ItemStack, slot: int) -> Array:
	var r: ItemRecipe = recipe_for(tool, held)
	return ["%s %s" % [r.prompt, held.label()], &"craft", [slot]] if r != null else []


# --------------------------------------------------------------------------- hôte

func _on_craft(peer: int, args: Array) -> void:
	if args.size() < 2:
		return
	var key: String = String(args[0])
	var slot: int = int(args[1])
	var found: Array = game.items.ground(key)
	var target: ItemStack = game.items.inventory_of(peer).get_slot(slot)
	var r: ItemRecipe = recipe_for(found[0] as ItemStack, target) if not found.is_empty() else null
	if r == null:
		return
	if not _in_range(peer, found[1] as Vector3):
		game.items.tell(peer, MSG_FAR)
		return
	var secs: float = r.duration_with(found[0] as ItemStack)
	jobs[peer] = {"recipe": r, "key": key, "slot": slot, "stack": target.copy(), "left": secs}
	game.items.tell(peer, MSG_START % [r.prompt, ceili(secs)])


func _physics_process(dt: float) -> void:
	if game != null and game.sync.is_host() and not jobs.is_empty():
		tick(dt)


## Hôte : avance les travaux en cours (public pour les tests).
func tick(dt: float) -> void:
	for peer: int in jobs.keys():
		var job: Dictionary = jobs[peer]
		var slot: int = int(job["slot"])
		var aimed: ItemStack = job["stack"]
		var found: Array = game.items.ground(String(job["key"]))
		var inv: Inventory = game.items.inventory_of(peer)
		var current: ItemStack = inv.get_slot(slot)
		var same: bool = current != null and inv.selected == slot and current.can_merge(aimed) and current.count == aimed.count
		if found.is_empty() or not same or not _in_range(peer, found[1] as Vector3):
			jobs.erase(peer)
			game.items.tell(peer, MSG_STOP)
			continue
		job["left"] = float(job["left"]) - dt
		if float(job["left"]) <= 0.0:
			jobs.erase(peer)
			_finish(peer, job, found[0] as ItemStack)


func _finish(peer: int, job: Dictionary, tool: ItemStack) -> void:
	var r: ItemRecipe = job["recipe"]
	var slot: int = int(job["slot"])
	var ctx := RecipeContext.new(tool)
	var result: ItemStack = r.apply(game.items.inventory_of(peer).get_slot(slot), ctx)
	game.items.set_slot(peer, slot, result)
	if ctx.tool_used > 0:
		game.items.consume_ground(String(job["key"]), ctx.tool_used)
	game.items.tell(peer, MSG_DONE % (result.label() if result != null else r.prompt))
	crafted.emit(peer, r, result)


func _in_range(peer: int, pos: Vector3) -> bool:
	var p: Node3D = game.players.get_node_or_null(NodePath(str(peer))) as Node3D if game.players != null else null
	return p != null and p.global_position.distance_to(pos) <= game.tuning.pickup_range
