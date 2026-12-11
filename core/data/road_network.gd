class_name RoadNetwork
extends RefCounted
## Réseau routier : polylignes avec hauteur et type par point, et index spatial
## pour les requêtes « quelle route près de ce point ? ».

enum Kind { DIRT, GRAVEL, PAVED }
const KIND_NAMES: PackedStringArray = ["terre", "gravier", "pavé/béton"]
## Surface (sons de pas) par type de route.
const SURFACES: Array[StringName] = [&"mud", &"stone", &"stone"]
const BUCKET := 16.0


class RoadPath:
	var points := PackedVector2Array() ## (x, z)
	var heights := PackedFloat32Array() ## hauteur de chaussée par point
	var kinds := PackedByteArray() ## Kind par point
	var width: float = 4.0
	## Établissements reliés (-1 = aucun). Une rue interne a from == to.
	var from_settlement: int = -1
	var to_settlement: int = -1

	func length() -> float:
		var l: float = 0.0
		for i: int in points.size() - 1:
			l += points[i].distance_to(points[i + 1])
		return l


## Résultat d'une requête : point le plus proche sur l'axe d'une route.
class Hit:
	var path: int = -1
	var segment: int = -1
	var t: float = 0.0
	var point := Vector2.ZERO
	var distance: float = INF ## distance à l'axe
	var half_width: float = 0.0
	var kind: int = Kind.DIRT
	var height: float = 0.0


var paths: Array[RoadPath] = []
var _buckets: Dictionary = {} ## Vector2i -> PackedInt32Array (path << 16 | segment)


func add_path(p: RoadPath) -> void:
	var pi: int = paths.size()
	paths.append(p)
	var pad: float = p.width * 0.5
	for s: int in p.points.size() - 1:
		var a: Vector2 = p.points[s]
		var b: Vector2 = p.points[s + 1]
		var lo: Vector2i = _bucket_of(Vector2(minf(a.x, b.x) - pad, minf(a.y, b.y) - pad))
		var hi: Vector2i = _bucket_of(Vector2(maxf(a.x, b.x) + pad, maxf(a.y, b.y) + pad))
		for by: int in range(lo.y, hi.y + 1):
			for bx: int in range(lo.x, hi.x + 1):
				var key := Vector2i(bx, by)
				var arr: PackedInt32Array = _buckets.get(key, PackedInt32Array())
				arr.append((pi << 16) | s)
				_buckets[key] = arr


## Route dont l'axe est le plus proche de p, dans un rayon max_dist ; null sinon.
func query(p: Vector2, max_dist: float = 24.0) -> Hit:
	var best: Hit = null
	var lo: Vector2i = _bucket_of(p - Vector2(max_dist, max_dist))
	var hi: Vector2i = _bucket_of(p + Vector2(max_dist, max_dist))
	for by: int in range(lo.y, hi.y + 1):
		for bx: int in range(lo.x, hi.x + 1):
			var arr: PackedInt32Array = _buckets.get(Vector2i(bx, by), PackedInt32Array())
			for code: int in arr:
				var path: RoadPath = paths[code >> 16]
				var s: int = code & 0xffff
				var a: Vector2 = path.points[s]
				var b: Vector2 = path.points[s + 1]
				var ab: Vector2 = b - a
				var len2: float = maxf(ab.length_squared(), 1e-6)
				var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
				var q: Vector2 = a + ab * t
				var d: float = p.distance_to(q)
				if d <= max_dist and (best == null or d < best.distance):
					best = Hit.new()
					best.path = code >> 16
					best.segment = s
					best.t = t
					best.point = q
					best.distance = d
					best.half_width = path.width * 0.5
					best.kind = path.kinds[s] if t < 0.5 else path.kinds[s + 1]
					best.height = lerpf(path.heights[s], path.heights[s + 1], t)
	return best


## Distance de p au bord de chaussée le plus proche (négative sur la route, INF si loin).
func edge_distance(p: Vector2, max_dist: float = 24.0) -> float:
	var h: Hit = query(p, max_dist)
	return INF if h == null else h.distance - h.half_width


func total_length() -> float:
	var l: float = 0.0
	for p: RoadPath in paths:
		l += p.length()
	return l


func _bucket_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / BUCKET)), int(floor(p.y / BUCKET)))
