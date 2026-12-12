class_name FrontDoorCriterion
extends ShelterCriterion
## La maison a une porte d'entrée avec un battant qui se ferme (ni arrachée, ni absente, ni
## sortie d'un gond).


func passes(house: ProceduralHouse) -> bool:
	return front_door_info(house) != null


## Porte d'entrée utilisable (battant articulé, corps construit) ; null sinon.
static func front_door_info(house: ProceduralHouse) -> OpeningsData.DoorInfo:
	var data: OpeningsData = OpeningsData.of(house.ctx) if house != null and house.ctx != null else null
	if data == null:
		return null
	for info: OpeningsData.DoorInfo in data.doors:
		if info.role != &"front":
			continue
		if closable(info):
			return info
	return null


## Battant articulé qui se ferme (ouvert, entrouvert ou fermé) et construit.
static func closable(info: OpeningsData.DoorInfo) -> bool:
	var s: int = info.state
	var hinged: bool = s == OpeningsData.DoorState.OPEN or s == OpeningsData.DoorState.AJAR or s == OpeningsData.DoorState.CLOSED
	return hinged and info.door != null
