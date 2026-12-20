class_name UndergroundRoomTypes
extends RefCounted
## Registre des archétypes de salle. Ajouter une salle = un .tres UndergroundRoomType dans rooms/
## + une ligne ici (+ une ligne dans docs/CATALOGUE.md, section 6).

const LIST: Array[UndergroundRoomType] = [
	preload("res://procgen/underground/rooms/chambre.tres"),
	preload("res://procgen/underground/rooms/depot.tres"),
	preload("res://procgen/underground/rooms/effondree.tres"),
	preload("res://procgen/underground/rooms/front.tres"),
]


static func by_id(id: StringName) -> UndergroundRoomType:
	for t: UndergroundRoomType in LIST:
		if t.id == id:
			return t
	return null


## Tire un archétype (dead_end : ceux de bout de galerie, sinon les autres). null si aucun.
static func pick(rng: RandomNumberGenerator, dead_end: bool) -> UndergroundRoomType:
	var total: float = 0.0
	for t: UndergroundRoomType in LIST:
		if t.dead_end == dead_end:
			total += t.weight
	var roll: float = rng.randf() * total
	for t: UndergroundRoomType in LIST:
		if t.dead_end != dead_end:
			continue
		roll -= t.weight
		if roll <= 0.0:
			return t
	return null
