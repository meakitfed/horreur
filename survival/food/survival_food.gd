class_name SurvivalFood
extends Node
## Nourriture et maladies (nœud « Food » de SurvivalGame), hôte = autorité :
## - ingestion : le clic gauche (demande use) sur un objet consommable (ItemComponent.consumable)
##   lance une prise de tuning.eat_seconds, interrompue si le joueur change d'objet en main ; puis
##   un exemplaire est retiré et chaque composant reçoit on_consume(ConsumeContext) ;
## - maladies : contract (immunité = effet au tag du vaccin, puis tirage infect_chance au RNG de
##   l'hôte), DiseaseCarrier par pair (stades appliqués comme effets), cure_tagged ;
## - pilules (tag « pilule ») : si tuning.shuffle_pill_colors, les effets d'une couleur sont ceux
##   d'une autre, mélange tiré de la graine du monde. La faim s'écoule dans SurvivorStats.

const NODE_NAME := &"Food"
const PILL_TAG := &"pilule"
const MSG_EATING := "%s…"
const MSG_STOP := "Interrompu"

## Hôte : un exemplaire vient d'être consommé.
signal consumed(peer: int, stack: ItemStack)
## Hôte : un joueur vient d'attraper une maladie.
signal infected(peer: int, disease: DiseaseDef)

var game: SurvivalGame
## RNG de l'hôte (contamination) ; les tests peuvent le graine.
var rng := RandomNumberGenerator.new()
## Hôte : maladies en cours par pair.
var carriers: Dictionary[int, DiseaseCarrier] = {}
## Hôte : prise en cours par pair : { slot, stack (copie visée), left (s) }.
var eating: Dictionary[int, Dictionary] = {}


func _init() -> void:
	name = NODE_NAME
	rng.randomize()


func _ready() -> void:
	game.items.item_used.connect(_on_item_used)


func carrier_of(peer: int) -> DiseaseCarrier:
	if not carriers.has(peer):
		carriers[peer] = DiseaseCarrier.new()
	return carriers[peer]


static func is_consumable(d: ItemDef) -> bool:
	if d == null:
		return false
	for c: ItemComponent in d.components:
		if c != null and c.consumable():
			return true
	return false


# --------------------------------------------------------------------------- ingestion (hôte)

func _on_item_used(peer: int, slot: int, stack: ItemStack) -> void:
	if eating.has(peer) or stack == null or not is_consumable(stack.def()):
		return
	eating[peer] = {"slot": slot, "stack": stack.copy(), "left": game.tuning.eat_seconds}
	game.items.tell(peer, MSG_EATING % stack.def().name)
	game.hands.start(peer, HandJobs.use_action(stack.def()))


func _physics_process(dt: float) -> void:
	if game == null or not game.sync.is_host():
		return
	tick(dt)


## Hôte : avance prises et maladies (public pour les tests).
func tick(dt: float) -> void:
	for peer: int in eating.keys():
		var e: Dictionary = eating[peer]
		var slot: int = int(e["slot"])
		var inv: Inventory = game.items.inventory_of(peer)
		var current: ItemStack = inv.get_slot(slot)
		if current == null or inv.selected != slot or not current.can_merge(e["stack"] as ItemStack):
			eating.erase(peer)
			game.hands.stop(peer)
			game.items.tell(peer, MSG_STOP)
			continue
		e["left"] = float(e["left"]) - dt
		if float(e["left"]) <= 0.0:
			eating.erase(peer)
			game.hands.stop(peer)
			var one: ItemStack = inv.remove(slot, 1)
			game.items.inventory_changed(peer)
			consume(peer, one)
	for peer: int in carriers:
		carriers[peer].tick(game.stats_of_peer(peer), dt)


## Hôte : le joueur du pair avale cet exemplaire (sans délai ; ne le retire d'aucun inventaire).
func consume(peer: int, stack: ItemStack) -> void:
	var d: ItemDef = stack.def() if stack != null else null
	if d == null:
		return
	var ctx := ConsumeContext.new(peer, stack, game.stats_of_peer(peer), self)
	for c: ItemComponent in components_for(d):
		c.on_consume(ctx)
	consumed.emit(peer, stack)


## Composants agissant à l'ingestion : ceux de l'objet, mais pour une pilule mélangée, les effets
## (ConsumeComponent) de la couleur tirée.
func components_for(d: ItemDef) -> Array[ItemComponent]:
	var src: ItemDef = pill_source(d)
	var out: Array[ItemComponent] = []
	for c: ItemComponent in d.components:
		if c != null and (src == d or not (c is ConsumeComponent)):
			out.append(c)
	if src != d:
		for c: ItemComponent in src.components:
			if c is ConsumeComponent:
				out.append(c)
	return out


## Pilule dont cette couleur porte les effets (elle-même sans mélange).
func pill_source(d: ItemDef) -> ItemDef:
	if not game.tuning.shuffle_pill_colors or not d.has_tag(PILL_TAG):
		return d
	return pill_shuffle(_world_seed())[d]


## Couleur -> couleur dont elle porte les effets, permutation déterministe de la graine.
static func pill_shuffle(world_seed: int) -> Dictionary[ItemDef, ItemDef]:
	var pills: Array[ItemDef] = []
	for d: ItemDef in SurvivalRegistry.ITEMS:
		if d.has_tag(PILL_TAG):
			pills.append(d)
	pills.sort_custom(func(a: ItemDef, b: ItemDef) -> bool: return String(a.id) < String(b.id))
	var shuffled: Array[ItemDef] = pills.duplicate()
	var r := RandomNumberGenerator.new()
	r.seed = hash("pilules:%d" % world_seed)
	for i: int in range(shuffled.size() - 1, 0, -1):
		var j: int = r.randi_range(0, i)
		var t: ItemDef = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = t
	var out: Dictionary[ItemDef, ItemDef] = {}
	for i: int in pills.size():
		out[pills[i]] = shuffled[i]
	return out


func _world_seed() -> int:
	var world: Node = game.get_parent().get_node_or_null(^"World") if game.get_parent() != null else null
	var ctx: GenContext = world.get(&"ctx") as GenContext if world != null else null
	return ctx.seed_for("pilules") if ctx != null else 0


# --------------------------------------------------------------------------- maladies (hôte)

## Expose le joueur à une maladie : immunisé (effet au tag du vaccin) ou déjà malade -> rien ;
## sinon tirage infect_chance. Vrai s'il l'attrape.
func contract(peer: int, disease_id: StringName) -> bool:
	var d: DiseaseDef = SurvivalRegistry.disease(disease_id)
	var stats: SurvivorStats = game.stats_of_peer(peer)
	if d == null or is_immune(stats, d) or carrier_of(peer).has(d.id):
		return false
	if rng.randf() >= d.infect_chance:
		return false
	carrier_of(peer).infect(d)
	infected.emit(peer, d)
	return true


static func is_immune(stats: SurvivorStats, d: DiseaseDef) -> bool:
	return d.vaccine_tag != &"" and stats != null and stats.effects.has_tag(d.vaccine_tag)


## Guérit les maladies en cours soignées par l'un de ces tags ; renvoie leur nombre.
func cure_tagged(peer: int, tags: Array[StringName]) -> int:
	var c: DiseaseCarrier = carrier_of(peer)
	var n: int = 0
	for id: StringName in c.ids():
		if c.defs[id].is_cured_by(tags) and c.cure(game.stats_of_peer(peer), id):
			n += 1
	return n
