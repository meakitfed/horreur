class_name SurvivalShelter
extends Node
## Maisons sûres et barricades (nœud « Shelter » de SurvivalGame, même chemin chez tous).
## - Critères : ShelterEvaluator (SurvivalRegistry.CRITERIA), fonction pure de la graine : chaque
##   machine évalue elle-même ; en entrant dans une maison, le joueur local lit « Maison sûre (3/3) »
##   ou « Maison peu sûre (1/3) : toit troué ».
## - Porte d'entrée : un FrontDoor par maison (« FrontDoorShelter »), visée « Barricader (2/3
##   critères) » avec un objet à composant Barricade en main, de l'intérieur, porte fermée.
## - Demandes (client -> hôte) : barricade [graine] (pose : BarricadeComponent.seconds ou
##   tuning.barricade_seconds, interrompue si la main change, si le joueur s'éloigne ou si la porte
##   s'ouvre ; un exemplaire consommé), unbarricade [graine] (tuning.unbarricade_seconds, l'objet
##   revient dans l'inventaire). Diffusion : barricade [graine, id de l'objet | &""] ; arrivée
##   tardive : shelter_state [{graine: id}].
## - is_protected(joueur) -> ShelterQuery.Level (DEHORS / SOUS_TOIT / ABRI) pour le soleil.

## Une barricade a été posée (item != &"") ou retirée, chez tous.
signal barricade_changed(house_seed: int, item: StringName)

const NODE_NAME := &"Shelter"
const MSG_WORK := "Barricade…"
const MSG_UNDO := "Retrait de la barricade…"
const MSG_STOP := "Interrompu"
const MSG_OPEN := "Fermez d'abord la porte"
const MSG_OUTSIDE := "De l'intérieur seulement"
const MSG_FAR := "Trop loin"
const MSG_NO_ITEM := "Il faut de quoi barricader en main"
const MSG_SAFE := "Porte barricadée : abri sûr"
const MSG_UNSAFE := "Porte barricadée, mais %s"
const MSG_REMOVED := "Barricade retirée"
const MSG_FULL := "Inventaire plein"

var game: SurvivalGame
var evaluator := ShelterEvaluator.new()
## Maisons suivies (graine -> maison) et leur porte d'entrée (si elle se ferme).
var houses: Dictionary[int, ProceduralHouse] = {}
var doors: Dictionary[int, FrontDoor] = {}
## Barricades posées : graine -> id de l'objet (chez tous, état de l'hôte).
var barricades: Dictionary[int, StringName] = {}
## Hôte : travail en cours par pair : { seed, on, left, slot, stack }.
var jobs: Dictionary[int, Dictionary] = {}

var _local_house: int = 0
var _local_left: float = 0.0


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	var sync: SurvivalSync = game.sync
	sync.on_request(&"barricade", _on_barricade)
	sync.on_request(&"unbarricade", _on_unbarricade)
	sync.on_public(&"barricade", func(args: Array) -> void: set_barricade(int(args[0]), StringName(args[1])))
	sync.on_public(&"shelter_state", _apply_state)
	sync.on_late_join(func(peer: int) -> void: sync.send_public_to(peer, &"shelter_state", [barricades.duplicate()]))
	game.items.local_inventory_changed.connect(func(_inv: Inventory) -> void: refresh_doors())


## Nouveau monde : oublie maisons et barricades, suit ses maisons.
func bind_world(world_root: Node) -> void:
	for d: Variant in doors.values():  # Maisons de l'ancien monde peut-être déjà libérées.
		if is_instance_valid(d):
			var fd: FrontDoor = d
			if fd.get_parent() != null:
				fd.get_parent().remove_child(fd)
			fd.queue_free()
	houses.clear()
	doors.clear()
	barricades.clear()
	jobs.clear()
	evaluator.clear()
	_local_house = 0
	if world_root == null:
		return
	for n: Node in world_root.find_children("House_*", "", true, false):
		if n is ProceduralHouse:
			add_house(n as ProceduralHouse)


func add_house(h: ProceduralHouse) -> void:
	if h == null or h.ctx == null or houses.has(h.house_seed):
		return
	houses[h.house_seed] = h
	var f: FrontDoor = FrontDoor.create(h, evaluator.report(h), self)
	if f != null:
		doors[h.house_seed] = f
		h.add_child(f)
		f.refresh(_local_holds_barricade())


## Porte d'entrée suivie d'une maison (null si aucune ou libérée).
func door_of(house_seed: int) -> FrontDoor:
	var d: Variant = doors.get(house_seed)
	return d as FrontDoor if is_instance_valid(d) else null


func report_of(h: ProceduralHouse) -> ShelterReport:
	return evaluator.report(h)


## Maison où se trouve une position globale (null : dehors).
func house_at(global_pos: Vector3) -> ProceduralHouse:
	for h: Variant in houses.values():
		if is_instance_valid(h) and ShelterQuery.contains(h as ProceduralHouse, global_pos):
			return h as ProceduralHouse
	return null


## Niveau de protection d'un joueur (ou de tout Node3D).
func is_protected(player: Node3D) -> ShelterQuery.Level:
	if player == null:
		return ShelterQuery.Level.DEHORS
	var h: ProceduralHouse = house_at(player.global_position)
	if h == null:
		return ShelterQuery.Level.DEHORS
	return ShelterQuery.level_in(h, evaluator.report(h), barricades.has(h.house_seed))


func is_barricaded(house_seed: int) -> bool:
	return barricades.has(house_seed)


# --------------------------------------------------------------------------- interaction (local)

## Aiguillée par NetInteract (FrontDoor.net_route_interact), rejouée chez tous : seule la machine
## du joueur qui a interagi envoie la demande.
func net_front_door(house_seed: int) -> void:
	if multiplayer.get_remote_sender_id() != 0:
		return
	game.sync.request(&"unbarricade" if barricades.has(house_seed) else &"barricade", [house_seed])


## Visée « Barricader » des portes selon l'objet en main du joueur local.
func refresh_doors() -> void:
	var holding: bool = _local_holds_barricade()
	for d: Variant in doors.values():
		if is_instance_valid(d):
			(d as FrontDoor).refresh(holding)


func _local_holds_barricade() -> bool:
	return barricade_of(game.items.local_inventory().selected_stack()) != null


static func barricade_of(stack: ItemStack) -> BarricadeComponent:
	var d: ItemDef = stack.def() if stack != null else null
	return d.component(BarricadeComponent) as BarricadeComponent if d != null else null


func _process(dt: float) -> void:
	_local_left -= dt
	if _local_left > 0.0 or game == null or game.body_fx == null or game.body_fx.player == null:
		return
	_local_left = game.tuning.local_house_check_seconds
	var h: ProceduralHouse = house_at(game.body_fx.player.global_position)
	var s: int = h.house_seed if h != null else 0
	if s != _local_house:
		_local_house = s
		if h != null:
			game.items.message.emit(evaluator.report(h).describe())


# --------------------------------------------------------------------------- hôte

func _on_barricade(peer: int, args: Array) -> void:
	var f: FrontDoor = _door_for(peer, args)
	if f == null or barricades.has(f.house_seed) or jobs.has(peer):
		return
	var inv: Inventory = game.items.inventory_of(peer)
	var stack: ItemStack = inv.selected_stack()
	var comp: BarricadeComponent = barricade_of(stack)
	if comp == null:
		game.items.tell(peer, MSG_NO_ITEM)
		return
	if f.door != null and is_instance_valid(f.door) and f.door.is_open():
		game.items.tell(peer, MSG_OPEN)
		return
	var secs: float = comp.seconds if comp.seconds > 0.0 else game.tuning.barricade_seconds
	jobs[peer] = {"seed": f.house_seed, "on": true, "left": secs, "slot": inv.selected, "stack": stack.copy()}
	game.items.tell(peer, MSG_WORK)
	game.hands.start(peer, &"barricade", f.hand_point())


func _on_unbarricade(peer: int, args: Array) -> void:
	var f: FrontDoor = _door_for(peer, args)
	if f == null or not barricades.has(f.house_seed) or jobs.has(peer):
		return
	jobs[peer] = {"seed": f.house_seed, "on": false, "left": game.tuning.unbarricade_seconds}
	game.items.tell(peer, MSG_UNDO)
	game.hands.start(peer, &"unbarricade", f.hand_point())


## Porte visée par une demande, si le joueur est dedans et assez près (sinon message, null).
func _door_for(peer: int, args: Array) -> FrontDoor:
	if args.is_empty():
		return null
	var f: FrontDoor = door_of(int(args[0]))
	var player: Node3D = game.items._player(peer)
	if f == null or player == null:
		return null
	if player.global_position.distance_to(f.center()) > game.tuning.barricade_range:
		game.items.tell(peer, MSG_FAR)
		return null
	if house_at(player.global_position) != f.get_parent():
		game.items.tell(peer, MSG_OUTSIDE)
		return null
	return f


func _physics_process(dt: float) -> void:
	if game != null and game.sync.is_host():
		tick(dt)


## Hôte : avance les poses et retraits (public pour les tests).
func tick(dt: float) -> void:
	for peer: int in jobs.keys():
		var j: Dictionary = jobs[peer]
		if not _job_valid(peer, j):
			jobs.erase(peer)
			game.hands.stop(peer)
			game.items.tell(peer, MSG_STOP)
			continue
		j["left"] = float(j["left"]) - dt
		if float(j["left"]) > 0.0:
			continue
		jobs.erase(peer)
		game.hands.stop(peer)
		_finish(peer, j)


func _job_valid(peer: int, j: Dictionary) -> bool:
	var f: FrontDoor = door_of(int(j["seed"]))
	var player: Node3D = game.items._player(peer)
	if f == null or player == null or player.global_position.distance_to(f.center()) > game.tuning.barricade_range:
		return false
	if not bool(j["on"]):
		return barricades.has(f.house_seed)
	var inv: Inventory = game.items.inventory_of(peer)
	var current: ItemStack = inv.get_slot(int(j["slot"]))
	var door_open: bool = f.door != null and is_instance_valid(f.door) and f.door.is_open()
	return not door_open and current != null and inv.selected == int(j["slot"]) and current.can_merge(j["stack"] as ItemStack)


func _finish(peer: int, j: Dictionary) -> void:
	var house_seed: int = int(j["seed"])
	var inv: Inventory = game.items.inventory_of(peer)
	if bool(j["on"]):
		var one: ItemStack = inv.remove(int(j["slot"]), 1)
		game.items.inventory_changed(peer)
		game.sync.broadcast(&"barricade", [house_seed, one.id if one != null else (j["stack"] as ItemStack).id])
		var f: FrontDoor = door_of(house_seed)
		var r: ShelterReport = f.report if f != null else null
		game.items.tell(peer, MSG_SAFE if r != null and r.ok() else MSG_UNSAFE % (r.describe() if r != null else ""))
		return
	var back := ItemStack.new(barricades.get(house_seed, &""), 1)
	if back.def() != null and not inv.can_add(back):
		game.items.tell(peer, MSG_FULL)
		return
	if back.def() != null:
		inv.add(back)
		game.items.inventory_changed(peer)
	game.sync.broadcast(&"barricade", [house_seed, &""])
	game.items.tell(peer, MSG_REMOVED)


# --------------------------------------------------------------------------- diffusions (tous)

## Pose (item != &"") ou retire la barricade d'une maison (état de l'hôte).
func set_barricade(house_seed: int, item: StringName) -> void:
	if item == &"":
		barricades.erase(house_seed)
	else:
		barricades[house_seed] = item
	var f: FrontDoor = door_of(house_seed)
	if f != null and is_instance_valid(f):
		f.set_barricaded(item != &"")
		f.refresh(_local_holds_barricade())
	barricade_changed.emit(house_seed, item)


func _apply_state(args: Array) -> void:
	var state: Dictionary = args[0]
	for s: Variant in state:
		set_barricade(int(s), StringName(state[s]))
