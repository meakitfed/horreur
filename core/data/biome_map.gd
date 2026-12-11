class_name BiomeMap
extends RefCounted
## Poids de biomes par échantillon (somme ≈ 1), sur la même grille que la hauteur.

enum Biome { FOREST, FIELD, MARSH, BUILT }
const NAMES: PackedStringArray = ["forêt", "champ", "marais", "bâti"]

var layers: Array[MapGrid] = []


func _init(size: float, cell: float) -> void:
	for b: int in NAMES.size():
		layers.append(MapGrid.new(size, cell))


func weight(biome: int, p: Vector2) -> float:
	return layers[biome].sample(p)


func weights_at(p: Vector2) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	for g: MapGrid in layers:
		w.append(g.sample(p))
	return w


func dominant_at(p: Vector2) -> int:
	var best: int = 0
	var best_w: float = -1.0
	for b: int in layers.size():
		var w: float = layers[b].sample(p)
		if w > best_w:
			best_w = w
			best = b
	return best
