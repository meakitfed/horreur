class_name DecorRegistry
extends RefCounted
## Registre du décor : couches (ordre d'exécution), décors de pièce, histoires de pièce.
## Ajouter = 1 fichier + 1 ligne ici :
## - couche : layers/<nom>_layer.gd (extends DecorLayer) ;
## - décor de pièce : archetypes/decor/rooms/<nom>.tres (RoomDecor) ;
## - histoire de pièce : archetypes/decor/stories/<nom>.tres (DecorStory) ;
## - règle de pose propre au décor : rules/<nom>.gd (extends PlacementRule), référencée par un .tres.

## Ordre : les tableaux (murs, et tableaux décrochés au sol) et les textiles (tapis) passent avant
## les objets au sol ; la poussière et les salissures à la fin.
const LAYERS: Array[Script] = [
	preload("res://procgen/house/features/decor/layers/paintings_layer.gd"),
	preload("res://procgen/house/features/decor/layers/textiles_layer.gd"),
	preload("res://procgen/house/features/decor/layers/objects_layer.gd"),
	preload("res://procgen/house/features/decor/layers/dust_layer.gd"),
	preload("res://procgen/house/features/decor/layers/grime_layer.gd"),
]

const ROOMS: PackedStringArray = [
	"res://procgen/house/archetypes/decor/rooms/living.tres",
	"res://procgen/house/archetypes/decor/rooms/dining.tres",
	"res://procgen/house/archetypes/decor/rooms/kitchen.tres",
	"res://procgen/house/archetypes/decor/rooms/bedroom.tres",
	"res://procgen/house/archetypes/decor/rooms/bathroom.tres",
	"res://procgen/house/archetypes/decor/rooms/study.tres",
	"res://procgen/house/archetypes/decor/rooms/hall.tres",
	"res://procgen/house/archetypes/decor/rooms/cellar.tres",
	"res://procgen/house/archetypes/decor/rooms/attic.tres",
]

## Ordre = ordre des tirages (ajouter à la fin).
const STORIES: PackedStringArray = [
	"res://procgen/house/archetypes/decor/stories/ordinary.tres",
	"res://procgen/house/archetypes/decor/stories/ransacked.tres",
	"res://procgen/house/archetypes/decor/stories/hasty_departure.tres",
	"res://procgen/house/archetypes/decor/stories/child_room.tres",
	"res://procgen/house/archetypes/decor/stories/sealed.tres",
]

static var _layers: Array[DecorLayer] = []
static var _rooms: Array[RoomDecor] = []
static var _stories: Array[DecorStory] = []


static func layers() -> Array[DecorLayer]:
	if _layers.is_empty():
		for s: Script in LAYERS:
			_layers.append(s.new() as DecorLayer)
	return _layers


static func rooms() -> Array[RoomDecor]:
	if _rooms.is_empty():
		for p: String in ROOMS:
			_rooms.append(load(p) as RoomDecor)
	return _rooms


static func stories() -> Array[DecorStory]:
	if _stories.is_empty():
		for p: String in STORIES:
			_stories.append(load(p) as DecorStory)
	return _stories
