class_name SurvivalRecipes
extends Node
## Recettes (nœud « Recipes » de SurvivalGame) :
## - au sol : viser un outil posé (réchaud) avec un objet compatible en main -> invite « [E] Cuire
##   <objet> » (SurvivalItems.verb_providers) -> demande craft [clé de l'outil, emplacement] ;
## - dans l'inventaire (Tab, « Combiner ») : demande combine [emplacement de l'outil, emplacement de
##   l'objet], seulement pour une recette `in_inventory` (sinon : « posez d'abord l'outil »).
## L'hôte vérifie, attend la durée (interrompue si l'objet change, si le joueur s'éloigne de l'outil
## posé ou si l'outil disparaît), puis applique ItemRecipe.actions.

const NODE_NAME := &"Recipes"
const MSG_FAR := "Trop loin"
const MSG_STOP := "Interrompu"
const MSG_START := "%s… (%d s)"
const MSG_DONE := "%s : terminé"
const MSG_PUT_DOWN := "Posez d'abord %s au sol (%s) pour %s"

## Hôte : une recette vient d'être appliquée (pile résultante dans l'emplacement).
signal crafted(peer: int, recipe: ItemRecipe, stack: ItemStack)

var game: SurvivalGame
## Recettes connues (le registre ; les tests peuvent en ajouter).
var recipes: Array[ItemRecipe] = []
## Hôte : travail en cours par pair : { recipe, key (outil posé) | tool_slot (outil dans le sac),
## tool (pile de l'outil), slot, stack (pile visée), left (s) }.
var jobs: Dictionary[int, Dictionary] = {}


func _init() -> void:
	name = NODE_NAME
	recipes.assign(SurvivalRegistry.RECIPES)


func _ready() -> void:
	game.sync.on_request(&"craft", _on_craft)
	game.sync.on_request(&"combine", _on_combine)
	game.items.verb_providers.append(_verb)


## Première recette applicable à cet outil et à cette pile (null sinon).
static func recipe_for(tool: ItemStack, target: ItemStack, list: Array[ItemRecipe] = []) -> ItemRecipe:
	for r: ItemRecipe in (list if not list.is_empty() else SurvivalRegistry.RECIPES):
		if r.matches(tool, target):
			return r
	return null


## Recette d'un outil et d'une pile parmi les recettes connues.
func find(tool: ItemStack, target: ItemStack) -> ItemRecipe:
	return recipe_for(tool, target, recipes)


func _verb(tool: ItemStack, held: ItemStack, slot: int) -> Array:
	var r: ItemRecipe = find(tool, held)
	return ["%s %s" % [r.prompt, held.label()], &"craft", [slot]] if r != null else []


# --------------------------------------------------------------------------- hôte

func _on_craft(peer: int, args: Array) -> void:
	if args.size() < 2:
		return
	var key: String = String(args[0])
	var slot: int = int(args[1])
	var found: Array = game.items.ground(key)
	var target: ItemStack = game.items.inventory_of(peer).get_slot(slot)
	var r: ItemRecipe = find(found[0] as ItemStack, target) if not found.is_empty() else null
	if r == null:
		return
	if not _in_range(peer, found[1] as Vector3):
		game.items.tell(peer, MSG_FAR)
		return
	_start(peer, {"recipe": r, "key": key, "tool": found[0], "slot": slot, "stack": target.copy()})


## combine [emplacement de l'outil, emplacement de l'objet] (les deux dans l'inventaire).
func _on_combine(peer: int, args: Array) -> void:
	if args.size() < 2 or int(args[0]) == int(args[1]):
		return
	var inv: Inventory = game.items.inventory_of(peer)
	var tool_slot: int = int(args[0])
	var slot: int = int(args[1])
	var tool: ItemStack = inv.get_slot(tool_slot)
	var target: ItemStack = inv.get_slot(slot)
	var r: ItemRecipe = find(tool, target)
	if r == null:
		return
	if not r.in_inventory:
		var key: String = InteractionPrompt.key_label(&"drop")
		game.items.tell(peer, MSG_PUT_DOWN % [tool.label(), key, r.prompt.to_lower()])
		return
	_start(peer, {"recipe": r, "tool_slot": tool_slot, "tool": tool.copy(), "slot": slot, "stack": target.copy()})


func _start(peer: int, job: Dictionary) -> void:
	var r: ItemRecipe = job["recipe"]
	var secs: float = r.duration_with(job["tool"] as ItemStack)
	job["left"] = secs
	jobs[peer] = job
	game.items.tell(peer, MSG_START % [r.prompt, ceili(secs)])
	if job.has("key"):  # Outil posé : l'objet en main est tenu au-dessus.
		var found: Array = game.items.ground(String(job["key"]))
		game.hands.start(peer, r.hand_action, found[1] as Vector3)


func _physics_process(dt: float) -> void:
	if game != null and game.sync.is_host() and not jobs.is_empty():
		tick(dt)


## Hôte : avance les travaux en cours (public pour les tests).
func tick(dt: float) -> void:
	for peer: int in jobs.keys():
		var job: Dictionary = jobs[peer]
		var tool: ItemStack = _tool_of(peer, job)
		if tool == null or not _target_kept(peer, job):
			jobs.erase(peer)
			game.hands.stop(peer)
			game.items.tell(peer, MSG_STOP)
			continue
		job["left"] = float(job["left"]) - dt
		if float(job["left"]) <= 0.0:
			jobs.erase(peer)
			game.hands.stop(peer)
			_finish(peer, job, tool)


## Outil d'un travail s'il est toujours là (posé et à portée, ou dans le même emplacement du sac).
func _tool_of(peer: int, job: Dictionary) -> ItemStack:
	if job.has("tool_slot"):
		var s: ItemStack = game.items.inventory_of(peer).get_slot(int(job["tool_slot"]))
		return s if s != null and s.can_merge(job["tool"] as ItemStack) else null
	var found: Array = game.items.ground(String(job["key"]))
	return found[0] as ItemStack if not found.is_empty() and _in_range(peer, found[1] as Vector3) else null


## La pile visée est intacte (et toujours en main pour une recette au sol).
func _target_kept(peer: int, job: Dictionary) -> bool:
	var slot: int = int(job["slot"])
	var aimed: ItemStack = job["stack"]
	var inv: Inventory = game.items.inventory_of(peer)
	var current: ItemStack = inv.get_slot(slot)
	var held_ok: bool = job.has("tool_slot") or inv.selected == slot
	return current != null and held_ok and current.can_merge(aimed) and current.count == aimed.count


func _finish(peer: int, job: Dictionary, tool: ItemStack) -> void:
	var r: ItemRecipe = job["recipe"]
	var slot: int = int(job["slot"])
	var ctx := RecipeContext.new(tool)
	var inv: Inventory = game.items.inventory_of(peer)
	var result: ItemStack = r.apply(inv.get_slot(slot), ctx)
	game.items.set_slot(peer, slot, result)
	if ctx.tool_used > 0:
		if job.has("tool_slot"):
			inv.remove(int(job["tool_slot"]), ctx.tool_used)
			game.items.inventory_changed(peer)
		else:
			game.items.consume_ground(String(job["key"]), ctx.tool_used)
	game.items.tell(peer, MSG_DONE % (result.label() if result != null else r.prompt))
	crafted.emit(peer, r, result)


func _in_range(peer: int, pos: Vector3) -> bool:
	var p: Node3D = game.players.get_node_or_null(NodePath(str(peer))) as Node3D if game.players != null else null
	return p != null and p.global_position.distance_to(pos) <= game.tuning.pickup_range
