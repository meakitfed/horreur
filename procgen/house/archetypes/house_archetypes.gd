class_name HouseArchetypes
extends RefCounted
## Registre des archétypes de maison : styles, pièces, événements d'histoire.
## Ajouter un archétype = créer son .tres (copier un voisin) + 1 ligne dans la liste ci-dessous.
## (Chemins chargés à la première utilisation : pas de dépendance circulaire avec HousePlan.)

const STYLES: PackedStringArray = [
	"res://procgen/house/archetypes/styles/rurale.tres",
	"res://procgen/house/archetypes/styles/ouvriere.tres",
	"res://procgen/house/archetypes/styles/bourgeoise.tres",
]

const ROOMS: PackedStringArray = [
	"res://procgen/house/archetypes/rooms/living.tres",
	"res://procgen/house/archetypes/rooms/dining.tres",
	"res://procgen/house/archetypes/rooms/study.tres",
	"res://procgen/house/archetypes/rooms/kitchen.tres",
	"res://procgen/house/archetypes/rooms/bedroom.tres",
	"res://procgen/house/archetypes/rooms/bathroom.tres",
	"res://procgen/house/archetypes/rooms/storage.tres",
	"res://procgen/house/archetypes/rooms/cellar.tres",
	"res://procgen/house/archetypes/rooms/hall.tres",
	"res://procgen/house/archetypes/rooms/corridor.tres",
	"res://procgen/house/archetypes/rooms/stairs.tres",
]

## Ordre = ordre des tirages (garder l'ordre pour le déterminisme ; ajouter à la fin).
const EVENTS: PackedStringArray = [
	"res://procgen/house/archetypes/events/abandoned.tres",
	"res://procgen/house/archetypes/events/looted.tres",
	"res://procgen/house/archetypes/events/flooded.tres",
]

static var _styles: Array[HouseStyle] = []
static var _rooms: Array[RoomArchetype] = []
static var _events: Array[HouseEvent] = []


static func styles() -> Array[HouseStyle]:
	if _styles.is_empty():
		for p: String in STYLES:
			_styles.append(load(p) as HouseStyle)
	return _styles


static func rooms() -> Array[RoomArchetype]:
	if _rooms.is_empty():
		for p: String in ROOMS:
			_rooms.append(load(p) as RoomArchetype)
	return _rooms


static func events() -> Array[HouseEvent]:
	if _events.is_empty():
		for p: String in EVENTS:
			_events.append(load(p) as HouseEvent)
	return _events


static func style(id: StringName) -> HouseStyle:
	for s: HouseStyle in styles():
		if s.id == id:
			return s
	return null


## Style d'une maison, tiré de sa graine seule (HousePlan le redemande à l'identique).
static func style_for_seed(house_seed: int) -> HouseStyle:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(house_seed) ^ 0x1b873593
	return Archetype.pick(rng, styles()) as HouseStyle


## Archétype d'une pièce : parmi ceux de son type qui l'acceptent, pondéré (niveau préféré).
static func room_for(room: HousePlan.Room, level_kind: int, style: HouseStyle, rng: RandomNumberGenerator) -> RoomArchetype:
	var pool: Array = []
	for a: RoomArchetype in rooms():
		if a.accepts(room, level_kind, style):
			pool.append(a)
	return Archetype.pick(rng, pool, func(a: Archetype) -> float:
		var ra: RoomArchetype = a
		return ra.weight * (ra.preferred_boost if ra.preferred_level == level_kind else 1.0)) as RoomArchetype
