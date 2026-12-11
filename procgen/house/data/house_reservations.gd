class_name HouseReservations
extends RefCounted
## Emplacements réservés d'une maison (boîtes dans le repère de la maison) : dégagement des
## portes, devant des fenêtres, cage d'escalier, meubles, trous, luminaires, tableaux...
## Une feature réserve ce qu'elle occupe ; les suivantes demandent is_free avant de poser.

class Entry:
	var level: int = 0
	## Pièce : id dans le niveau (-1 = aucune / plusieurs).
	var room: int = -1
	var box := AABB()
	var owner: StringName
	var kind: StringName


var entries: Array[Entry] = []


func reserve(level: int, room: int, box: AABB, owner: StringName, kind: StringName) -> Entry:
	var e := Entry.new()
	e.level = level
	e.room = room
	e.box = box
	e.owner = owner
	e.kind = kind
	entries.append(e)
	return e


## Réservation d'une empreinte au sol (de y0 à y1).
func reserve_rect(level: int, room: int, rect: Rect2, y0: float, y1: float, owner: StringName, kind: StringName) -> Entry:
	return reserve(level, room, AABB(Vector3(rect.position.x, y0, rect.position.y), Vector3(rect.size.x, y1 - y0, rect.size.y)), owner, kind)


## Réservations du niveau qui touchent box (kinds vide = toutes).
func query(level: int, box: AABB, kinds: Array[StringName] = []) -> Array[Entry]:
	var out: Array[Entry] = []
	for e: Entry in entries:
		if e.level == level and (kinds.is_empty() or kinds.has(e.kind)) and e.box.intersects(box):
			out.append(e)
	return out


func is_free(level: int, box: AABB, ignore_kinds: Array[StringName] = []) -> bool:
	for e: Entry in entries:
		if e.level == level and not ignore_kinds.has(e.kind) and e.box.intersects(box):
			return false
	return true


## Réservations d'une pièce (et celles sans pièce qui la touchent ne sont pas incluses).
func in_room(level: int, room: int, kinds: Array[StringName] = []) -> Array[Entry]:
	var out: Array[Entry] = []
	for e: Entry in entries:
		if e.level == level and e.room == room and (kinds.is_empty() or kinds.has(e.kind)):
			out.append(e)
	return out


func copy() -> HouseReservations:
	var r := HouseReservations.new()
	r.entries = entries.duplicate()
	return r
