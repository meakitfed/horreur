class_name PMShuffleBag
extends RefCounted
## Sac mélangé d'indices 0..size-1 : chaque indice sort une fois par tour, et le premier d'un
## nouveau tour n'est jamais le dernier du tour précédent (jamais deux fois le même de suite).

var size: int = 0
var _items: PackedInt32Array = []
var _last: int = -1


func _init(count: int = 1) -> void:
	size = maxi(count, 1)


func draw(rng: RandomNumberGenerator) -> int:
	if _items.is_empty():
		_refill(rng)
	var i: int = _items[_items.size() - 1]
	_items.resize(_items.size() - 1)
	_last = i
	return i


func _refill(rng: RandomNumberGenerator) -> void:
	_items.resize(size)
	for i: int in size:
		_items[i] = i
	for i: int in range(size - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = _items[i]
		_items[i] = _items[j]
		_items[j] = tmp
	# On tire par la fin : le prochain tiré ne doit pas répéter le dernier.
	if size > 1 and _items[size - 1] == _last:
		var tmp2: int = _items[0]
		_items[0] = _items[size - 1]
		_items[size - 1] = tmp2
