class_name SurvivalItems
extends Node
## Objets de la survie (nœud « Items » de SurvivalGame, même chemin chez tous). Hôte = autorité.
## - Inventaires (Inventory) : l'hôte tient celui de chaque pair et l'envoie à son propriétaire
##   (« inv ») ; le propriétaire choisit l'emplacement en main (local d'abord, puis « select »).
## - Demandes (client -> hôte, SurvivalSync) : pickup [clé], drop [emplacement], select
##   [emplacement], use [emplacement] (composants ItemComponent.use, puis signal item_used),
##   move [de, vers] (rangement : case vide, pile complétée ou échange).
## - Diffusions (hôte -> tous) : held [pair, id] (objet en main, HeldItemView), taken [clé],
##   dropped [clé, pile, position] ; msg [texte] au seul demandeur ; items_state à une arrivée.
## - Butin des maisons : LootPlacer (« Loot »), branché sur chaque monde généré (bind_world).
## - Verbes sur un objet posé (ex. « Cuire » avec un réchaud) : verb_providers (prompt_for, net_pickup).

## Hôte : un objet vient d'être utilisé (après les composants).
signal item_used(peer: int, slot: int, stack: ItemStack)
## Inventaire du joueur local modifié (copie reçue, ou celui de l'hôte).
signal local_inventory_changed(inv: Inventory)
## Message court pour le joueur local (« Inventaire plein »...).
signal message(text: String)

const NODE_NAME := &"Items"
const MSG_FULL := "Inventaire plein"
const MSG_GONE := "Déjà pris"
const MSG_FAR := "Trop loin"

var game: SurvivalGame
var loot: LootPlacer
## Hôte : inventaire de chaque pair ; client : le sien seulement.
var inventories: Dictionary[int, Inventory] = {}
## Objet en main de chaque joueur (id, &"" = rien), chez tous.
var held: Dictionary[int, StringName] = {}
## Objets lâchés au sol : clé -> [pile (Array), position globale], chez tous.
var dropped: Dictionary[String, Array] = {}
## Hôte : qui a lâché chaque objet au sol (clé -> pair).
var dropped_by: Dictionary[String, int] = {}

## Verbes proposés sur un objet posé selon l'objet en main : func(posé: ItemStack, en_main: ItemStack,
## emplacement: int) -> [invite, demande, args] ou [] ; la demande part avec [clé] + args.
var verb_providers: Array[Callable] = []

var _dropped_root: Node3D
var _drop_seq: int = 0


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	loot = LootPlacer.new()
	loot.items = self
	add_child(loot)
	_dropped_root = Node3D.new()
	_dropped_root.name = "Dropped"
	add_child(_dropped_root)
	var sync: SurvivalSync = game.sync
	sync.on_request(&"pickup", _on_pickup)
	sync.on_request(&"drop", _on_drop)
	sync.on_request(&"select", _on_select)
	sync.on_request(&"use", _on_use)
	sync.on_request(&"move", _on_move)
	sync.on_public(&"inv", _apply_inv)
	sync.on_public(&"held", _apply_held)
	sync.on_public(&"taken", _apply_taken)
	sync.on_public(&"dropped", _apply_dropped)
	sync.on_public(&"msg", func(args: Array) -> void: message.emit(String(args[0])))
	sync.on_public(&"items_state", _apply_state)
	sync.on_late_join(_send_state)


## Nouveau monde (racine de sa génération) : oublie butins et objets lâchés, suit ses maisons.
func bind_world(world_root: Node) -> void:
	loot.clear()
	for key: String in dropped.keys():
		_remove_dropped(key)
	if world_root == null:
		return
	for n: Node in world_root.find_children("House_*", "", true, false):
		if n is ProceduralHouse:
			loot.add_house(n as ProceduralHouse)


func local_peer() -> int:
	return multiplayer.get_unique_id() if is_inside_tree() and multiplayer.has_multiplayer_peer() else 1


func is_host() -> bool:
	return game.sync.is_host()


## Inventaire d'un pair (créé vide au besoin).
func inventory_of(peer: int) -> Inventory:
	var inv: Inventory = inventories.get(peer)
	if inv == null:
		inv = Inventory.new(game.tuning.inventory_slots)
		inventories[peer] = inv
	return inv


func local_inventory() -> Inventory:
	return inventory_of(local_peer())


# --------------------------------------------------------------------------- demandes (local)

func request_pickup(key: String) -> void:
	game.sync.request(&"pickup", [key])


func request_drop(slot: int) -> void:
	if game.tuning.drop_enabled:
		game.sync.request(&"drop", [slot])


func request_move(from: int, to: int) -> void:
	game.sync.request(&"move", [from, to])


func request_use(slot: int) -> void:
	game.sync.request(&"use", [slot])


## Choisit l'emplacement en main (tout de suite chez soi, puis chez l'hôte).
func select(slot: int) -> void:
	var inv: Inventory = local_inventory()
	inv.select(slot)
	local_inventory_changed.emit(inv)
	game.sync.request(&"select", [inv.selected])


## Interaction aiguillée par NetInteract (Pickup.net_route_interact) : rejouée chez tous, seule la
## machine du joueur qui a interagi (appel local, pas de RPC en cours) envoie la demande : un verbe
## (verb_providers) s'il y en a un pour l'objet en main, sinon le ramassage.
func net_pickup(key: String) -> void:
	if multiplayer.get_remote_sender_id() != 0:
		return
	var found: Array = ground(key)
	var verb: Array = _verb_for(found[0] as ItemStack) if not found.is_empty() else []
	if verb.is_empty():
		request_pickup(key)
	else:
		game.sync.request(verb[1] as StringName, [key] + (verb[2] as Array))


## Invite d'un objet posé pour le joueur local (verbe selon l'objet en main, sinon « Ramasser »).
func prompt_for(stack: ItemStack) -> String:
	var verb: Array = _verb_for(stack)
	return String(verb[0]) if not verb.is_empty() else Pickup.PROMPT % (stack.label() if stack != null else "")


func _verb_for(stack: ItemStack) -> Array:
	var inv: Inventory = local_inventory()
	var held_stack: ItemStack = inv.selected_stack()
	if stack == null or held_stack == null:
		return []
	for provider: Callable in verb_providers:
		var v: Array = provider.call(stack, held_stack, inv.selected)
		if v.size() >= 3:
			return v
	return []


## Objet au sol (posé ou lâché) d'une clé : [pile, position globale], [] s'il n'y est plus.
func ground(key: String) -> Array:
	var found: Array = dropped.get(key, []) if key.begins_with("d:") else loot.available(key)
	if found.is_empty():
		return []
	var stack: ItemStack = (found[0] as ItemStack) if found[0] is ItemStack else ItemStack.from_array(found[0] as Array)
	return [stack, found[1]]


# --------------------------------------------------------------------------- hôte

func _on_pickup(peer: int, args: Array) -> void:
	if args.is_empty():
		return
	var key: String = String(args[0])
	var found: Array = ground(key)
	if found.is_empty():
		_tell(peer, MSG_GONE)
		return
	var stack: ItemStack = found[0]
	var player: Node3D = _player(peer)
	if player == null or player.global_position.distance_to(found[1] as Vector3) > game.tuning.pickup_range:
		_tell(peer, MSG_FAR)
		return
	var inv: Inventory = inventory_of(peer)
	if not inv.can_add(stack):
		_tell(peer, MSG_FULL)
		return
	inv.add(stack)
	game.sync.broadcast(&"taken", [key])
	_send_inv(peer)
	_update_held(peer)


func _on_drop(peer: int, args: Array) -> void:
	if not args.is_empty() and game.tuning.drop_enabled:
		drop(peer, int(args[0]))


## Hôte : le joueur pose count exemplaires de l'emplacement devant lui (< 0 : toute la pile). Rend la
## clé de l'objet posé ("" : rien).
func drop(peer: int, slot: int, count: int = -1) -> String:
	var player: Node3D = _player(peer)
	var stack: ItemStack = inventory_of(peer).remove(slot, count) if player != null else null
	if stack == null:
		return ""
	var key: String = _place(stack, _drop_point(player), peer)
	_send_inv(peer)
	_update_held(peer)
	return key


## Hôte : pose une pile au sol ; by : pair qui l'a lâchée (0 : inconnu).
func _place(stack: ItemStack, at: Vector3, by: int) -> String:
	_drop_seq += 1
	var key: String = "d:%d" % _drop_seq
	dropped_by[key] = by
	game.sync.broadcast(&"dropped", [key, stack.to_array(), at])
	return key


func _on_select(peer: int, args: Array) -> void:
	if args.is_empty():
		return
	var inv: Inventory = inventory_of(peer)
	inv.selected = clampi(int(args[0]), 0, inv.size() - 1)
	_update_held(peer)


func _on_use(peer: int, args: Array) -> void:
	if args.is_empty():
		return
	var slot: int = int(args[0])
	var stack: ItemStack = inventory_of(peer).get_slot(slot)
	var d: ItemDef = stack.def() if stack != null else null
	if d == null:
		return
	for c: ItemComponent in d.components:
		if c != null and c.use(self, peer, slot):
			break
	item_used.emit(peer, slot, stack)


## move [de, vers] : range l'inventaire (case vide, pile complétée ou échange).
func _on_move(peer: int, args: Array) -> void:
	if args.size() >= 2 and inventory_of(peer).move(int(args[0]), int(args[1])):
		inventory_changed(peer)


## Hôte : inventaire modifié par un autre système (phases suivantes) -> propriétaire et main.
func inventory_changed(peer: int) -> void:
	_send_inv(peer)
	_update_held(peer)


## Hôte : remplace la pile d'un emplacement (null = vide) et prévient le propriétaire.
func set_slot(peer: int, slot: int, stack: ItemStack) -> void:
	var inv: Inventory = inventory_of(peer)
	if slot < 0 or slot >= inv.size():
		return
	inv.slots[slot] = stack
	inv.changed.emit()
	inventory_changed(peer)


## Hôte : retire n exemplaires d'un objet au sol (le reste reste posé au même endroit).
func consume_ground(key: String, n: int) -> void:
	var found: Array = ground(key)
	if found.is_empty() or n <= 0:
		return
	var stack: ItemStack = found[0]
	var by: int = dropped_by.get(key, 0)
	game.sync.broadcast(&"taken", [key])
	if stack.count > n:
		_place(ItemStack.new(stack.id, stack.count - n, stack.state.duplicate(true)), found[1] as Vector3, by)


## Hôte : message court au joueur d'un pair.
func tell(peer: int, text: String) -> void:
	_tell(peer, text)


func _send_inv(peer: int) -> void:
	var inv: Inventory = inventory_of(peer)
	if peer == local_peer():
		local_inventory_changed.emit(inv)
	elif NetPeers.world_ready.has(peer):  # Sinon : envoyé avec l'état complet (_send_state).
		game.sync.send_public_to(peer, &"inv", [peer, inv.to_array()])


func _update_held(peer: int) -> void:
	var s: ItemStack = inventory_of(peer).selected_stack()
	var id: StringName = s.id if s != null else &""
	if held.get(peer, &"") != id:
		game.sync.broadcast(&"held", [peer, id])


func _tell(peer: int, text: String) -> void:
	if peer == local_peer():
		message.emit(text)
	elif NetPeers.world_ready.has(peer):
		game.sync.send_public_to(peer, &"msg", [text])


func _player(peer: int) -> Node3D:
	return game.players.get_node_or_null(NodePath(str(peer))) as Node3D if game.players != null else null


## Point au sol devant le joueur (rayon vers le bas sur la couche 1), sinon à ses pieds.
func _drop_point(player: Node3D) -> Vector3:
	var fwd: Vector3 = -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var p: Vector3 = player.global_position + fwd * game.tuning.drop_distance
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state if player.is_inside_tree() else null
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.8, p + Vector3.DOWN * 2.0, 1)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			return hit[&"position"]
	return p


## Hôte : tout l'état des objets pour un pair dont le monde vient d'être prêt.
func _send_state(peer: int) -> void:
	var drops: Array = []
	for key: String in dropped:
		drops.append([key, dropped[key][0], dropped[key][1]])
	var keys := PackedStringArray(loot.taken.keys())
	game.sync.send_public_to(peer, &"items_state", [keys, drops, held.duplicate()])
	game.sync.send_public_to(peer, &"inv", [peer, inventory_of(peer).to_array()])


# --------------------------------------------------------------------------- diffusions (tous)

func _apply_inv(args: Array) -> void:
	if args.size() < 2 or int(args[0]) != local_peer() or is_host():
		return
	var inv: Inventory = local_inventory()
	var mine: int = inv.selected  # Le choix de la main reste local (déjà envoyé à l'hôte).
	inv.apply_array(args[1] as Array)
	inv.selected = clampi(mine, 0, inv.size() - 1)
	local_inventory_changed.emit(inv)


func _apply_held(args: Array) -> void:
	var peer: int = int(args[0])
	held[peer] = StringName(args[1])
	HeldItemView.show_on(_player(peer), held[peer])


func _apply_taken(args: Array) -> void:
	var key: String = String(args[0])
	if key.begins_with("d:"):
		_remove_dropped(key)
	else:
		loot.mark_taken(key)


func _apply_dropped(args: Array) -> void:
	var key: String = String(args[0])
	var stack: ItemStack = ItemStack.from_array(args[1] as Array)
	if stack == null or dropped.has(key):
		return
	dropped[key] = [args[1], args[2]]
	var p: Pickup = Pickup.create(key, stack, self)
	p.position = args[2] as Vector3
	_dropped_root.add_child(p)
	var n: int = int(key.trim_prefix("d:")) if key.trim_prefix("d:").is_valid_int() else 0
	_drop_seq = maxi(_drop_seq, n)


func _apply_state(args: Array) -> void:
	for key: String in args[0] as PackedStringArray:
		loot.mark_taken(key)
	for d: Array in args[1] as Array:
		_apply_dropped(d)
	var h: Dictionary = args[2]
	for peer: Variant in h:
		_apply_held([int(peer), h[peer]])


func _remove_dropped(key: String) -> void:
	dropped.erase(key)
	dropped_by.erase(key)
	var n: Node = _dropped_root.get_node_or_null(NodePath("Pickup_" + key.replace(":", "_")))
	if n != null:
		_dropped_root.remove_child(n)
		n.queue_free()


func dropped_node(key: String) -> Pickup:
	return _dropped_root.get_node_or_null(NodePath("Pickup_" + key.replace(":", "_"))) as Pickup
