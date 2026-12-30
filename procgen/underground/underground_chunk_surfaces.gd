class_name UndergroundChunkSurfaces
extends RefCounted
## Surface de terre de chaque tronçon d'un réseau (UndergroundSurface) : relue si elle est déjà
## calculée (WorldMemo), sinon maillée sur les threads de travail. Chaque tâche a son propre champ
## (UndergroundField) : partager ses objets entre threads annulerait tout le gain (compteurs de
## références disputés), et au-delà de THREADS il n'y en a plus (mesuré : 14 tâches de front sont plus
## lentes que 2). Le champ étant une fonction pure du réseau, le résultat est le même.

const THREADS := 3

var net: UndergroundNetwork
var memo: WorldMemo
## Hauteurs à mailler d'une case (UndergroundBuilder.y_range) et haut des murs à ciel ouvert.
var y_range: Callable
var clip: Callable


## Surfaces par tronçon ; chunks : tronçon -> cases.
func build(chunks: Dictionary[Vector2i, Array]) -> Dictionary[Vector2i, UndergroundSurface]:
	var out: Dictionary[Vector2i, UndergroundSurface] = {}
	var keys: Array[Vector2i] = []
	var todo: Array[UndergroundSurface] = []
	for key: Vector2i in chunks:
		var surf := UndergroundSurface.new(UndergroundField.new(net))
		surf.clip = clip
		out[key] = surf
		if memo.has(_key(key)):
			surf.restore(memo.fetch(_key(key)))
		else:
			keys.append(key)
			todo.append(surf)
	if todo.is_empty():
		return out
	var share := func(k: int) -> void:
		for i: int in range(k, todo.size(), THREADS):
			_mesh(todo[i], chunks[keys[i]])
	var task: int = WorkerTasks.group(share, THREADS, "Mines : parois")
	WorkerTasks.finish_group(task)
	for i: int in keys.size():
		memo.put(_key(keys[i]), todo[i].arrays())
	return out


func _mesh(surf: UndergroundSurface, cells: Array) -> void:
	for at: Vector2i in cells:
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if not UndergroundField.meshed(c):
			continue
		var yr: Vector2 = y_range.call(c)
		surf.clipped = c.role == UndergroundNetwork.Role.TRENCH or c.shaft > 0.0
		surf.add_cell(c, yr.x, yr.y)


func _key(key: Vector2i) -> String:
	return "mine/%d/%d_%d" % [net.id, key.x, key.y]
