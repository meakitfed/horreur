class_name LootPlacer
extends Node
## Butin des maisons (nœud « Loot » de SurvivalItems, chez tous) :
## - contenu déterministe : emplacement publié par la maison (LootSpotsFeature) -> table du type de
##   pièce -> tirage avec ctx.seed_for("loot/<emplacement>") ; adresse stable « <graine>:<index> » ;
## - les objets (Pickup) ne sont créés que quand le détail de la maison est chargé (HouseStreamer)
##   et détruits avec lui, sous un nœud « Loot » de la maison ;
## - butins pris (taken) : tenus par l'hôte, diffusés (SurvivalItems), respectés à chaque chargement.

const NODE_NAME := &"Loot"

var items: SurvivalItems
## Clés des butins pris (pour toute la partie : tuning.loot_respawn = false).
var taken: Dictionary[String, bool] = {}
var _houses: Dictionary[int, ProceduralHouse] = {}
var _links: Dictionary[int, Callable] = {}


func _init() -> void:
	name = NODE_NAME


## Suit une maison : pose son butin quand son détail est chargé.
func add_house(h: ProceduralHouse) -> void:
	if h == null or _houses.has(h.house_seed):
		return
	_houses[h.house_seed] = h
	_links[h.house_seed] = _on_detail_changed.bind(h)
	h.detail_changed.connect(_links[h.house_seed])
	if h.detail_loaded:
		_spawn(h)


## Nouveau monde : oublie maisons et butins pris.
func clear() -> void:
	for seed_value: int in _houses:
		var h: ProceduralHouse = _houses[seed_value]
		if is_instance_valid(h):
			if h.detail_changed.is_connected(_links[seed_value]):
				h.detail_changed.disconnect(_links[seed_value])
			_despawn(h)
	_houses.clear()
	_links.clear()
	taken.clear()


func houses() -> Array[ProceduralHouse]:
	var out: Array[ProceduralHouse] = []
	for h: ProceduralHouse in _houses.values():
		if is_instance_valid(h):
			out.append(h)
	return out


static func spots_of(h: ProceduralHouse) -> Array[LootSpot]:
	var out: Array[LootSpot] = []
	if h == null or h.ctx == null:
		return out
	var v: Variant = h.ctx.data(LootSpotsFeature.KEY)
	if v is Array:
		out.assign(v as Array)
	return out


static func key_of(h: ProceduralHouse, spot: LootSpot) -> String:
	return "%d:%d" % [h.house_seed, spot.index]


## Contenu d'un emplacement (null = rien) : même graine -> même objet, même quantité, même état.
static func loot_at(h: ProceduralHouse, spot: LootSpot) -> ItemStack:
	var table: LootTable = SurvivalRegistry.loot_table_for(spot.room_type, spot.surface)
	if table == null:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = h.ctx.seed_for("loot/%d" % spot.index)
	return table.roll(rng)


## Tout le butin d'une maison (pris compris) : clé -> pile.
static func loot_of(h: ProceduralHouse) -> Dictionary[String, ItemStack]:
	var out: Dictionary[String, ItemStack] = {}
	for s: LootSpot in spots_of(h):
		var stack: ItemStack = loot_at(h, s)
		if stack != null:
			out[key_of(h, s)] = stack
	return out


## Butin encore disponible à cette adresse : [pile, position globale], ou [] (pris, vide, inconnu).
func available(key: String) -> Array:
	if taken.has(key):
		return []
	var parts: PackedStringArray = key.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return []
	var h: ProceduralHouse = _houses.get(int(parts[0]))
	if h == null or not is_instance_valid(h):
		return []
	var spots: Array[LootSpot] = spots_of(h)
	var i: int = int(parts[1])
	if i < 0 or i >= spots.size():
		return []
	var stack: ItemStack = loot_at(h, spots[i])
	return [stack, h.to_global(spots[i].position)] if stack != null else []


## Marque un butin pris et retire son objet s'il est posé.
func mark_taken(key: String) -> void:
	taken[key] = true
	var n: Node = pickup_node(key)
	if n != null:
		n.get_parent().remove_child(n)
		n.queue_free()


## L'objet posé d'un butin (null s'il n'est pas chargé).
func pickup_node(key: String) -> Pickup:
	var parts: PackedStringArray = key.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int():
		return null
	var h: ProceduralHouse = _houses.get(int(parts[0]))
	if h == null or not is_instance_valid(h):
		return null
	var root: Node = h.get_node_or_null(NodePath(String(NODE_NAME)))
	return root.get_node_or_null(NodePath("Pickup_" + key.replace(":", "_"))) as Pickup if root != null else null


func _on_detail_changed(loaded: bool, h: ProceduralHouse) -> void:
	if loaded:
		_spawn(h)
	else:
		_despawn(h)


func _spawn(h: ProceduralHouse) -> void:
	_despawn(h)
	var root := Node3D.new()
	root.name = NODE_NAME
	for s: LootSpot in spots_of(h):
		var key: String = key_of(h, s)
		if taken.has(key):
			continue
		var stack: ItemStack = loot_at(h, s)
		if stack == null:
			continue
		var p: Pickup = Pickup.create(key, stack, items)
		p.position = s.position
		p.rotation.y = s.yaw
		root.add_child(p)
	h.add_child(root)


func _despawn(h: ProceduralHouse) -> void:
	var old: Node = h.get_node_or_null(NodePath(String(NODE_NAME)))
	if old != null:
		h.remove_child(old)
		old.queue_free()
