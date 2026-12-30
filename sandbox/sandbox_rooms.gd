class_name SandboxRooms
extends RefCounted
## Salles du bac à sable, dans l'ordre du hall. Ajouter une salle = 1 fichier (extends SandboxRoom) + 1 ligne.
## Le chien est au bout opposé aux cages et à la viande de l'atelier : il les sentirait.

const LIST: Array[GDScript] = [
	preload("res://sandbox/rooms/items_room.gd"),
	preload("res://sandbox/rooms/states_room.gd"),
	preload("res://sandbox/rooms/monsters_room.gd"),
	preload("res://sandbox/rooms/dog_room.gd"),
	preload("res://sandbox/rooms/sky_room.gd"),
	preload("res://sandbox/rooms/workshop_room.gd"),
]
