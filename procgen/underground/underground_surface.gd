class_name UndergroundSurface
extends RefCounted
## Maillage du champ (UndergroundField) case par case, par « surface nets » : un sommet par cube
## de la grille traversé par la surface, un quadrilatère par arête de la grille qui change de
## signe. La grille est commune à tout le réseau (pas V, échantillons décalés d'un demi-pas des
## bords de case) et une arête appartient à la case de son premier échantillon : deux cases
## voisines calculent les mêmes sommets sur leur bord, sans couture ni doublon de faces.
## Sortie : sommets, normales (gradient du champ, vers l'air), indices (faces avant de Godot
## vers l'air) et triangles de collision (mêmes faces).

const V := UndergroundField.V
## Colonnes possédées par côté du bloc d'une sonde (floor_below) : la verticale tombe au milieu.
const PROBE := 4
## Arêtes d'un cube en tableaux (coin de départ, coin d'arrivée) et position des coins.
const EA: PackedInt32Array = [0, 2, 4, 6, 0, 1, 4, 5, 0, 1, 2, 3]
const EB: PackedInt32Array = [1, 3, 5, 7, 2, 3, 6, 7, 4, 5, 6, 7]
const CORNERS: Array[Vector3] = [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0),
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)]

var field: UndergroundField
var net: UndergroundNetwork
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var indices := PackedInt32Array()
var faces := PackedVector3Array()
## Échantillons par côté de case.
var _n: int = 15
## Colonnes possédées par côté du bloc en cours (une case : _n ; une sonde : PROBE).
var _m: int = 15

# Grille de la case en cours.
var _nx: int = 0
var _ny: int = 0
var _i0: int = 0
var _j0: int = 0
var _k0: int = 0
var _vals := PackedFloat32Array()
var _cube := PackedInt32Array()
var _v8 := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
## Haut des murs à ciel ouvert : clip(x, z) -> y. Quand clipped (tranchées, puits), les sommets
## au-dessus y sont rabattus et les faces entièrement au-dessus omises : le haut des murs suit le
## terrain au lieu de s'arrêter à une hauteur fixe.
var clip: Callable
var clipped: bool = false
## 1 pour un sommet rabattu sur clip (parallèle à verts).
var _cut := PackedByteArray()


func _init(p_field: UndergroundField) -> void:
	field = p_field
	net = p_field.net
	_n = roundi(net.cell / V)


## Ajoute la surface de la case c entre les hauteurs y_lo et y_hi (y monde).
func add_cell(c: UndergroundNetwork.Cell, y_lo: float, y_hi: float) -> void:
	_m = _n
	_nx = _n + 2
	_i0 = c.at.x * _n - 1
	_k0 = c.at.y * _n - 1
	_j0 = floori(y_lo / V) - 1
	_ny = ceili(y_hi / V) + 1 - _j0 + 1
	_sample()
	_cube.resize((_nx - 1) * (_nx - 1) * (_ny - 1))
	_cube.fill(-1)
	_quads()


func _x(i: int) -> float:
	return -net.cell * 0.5 + (i + 0.5) * V


func _y(j: int) -> float:
	return (j + 0.5) * V


func _idx(i: int, j: int, k: int) -> int:
	return (i * _nx + k) * _ny + j


func _sample() -> void:
	_vals.resize(_nx * _nx * _ny)
	for i: int in _nx:
		var x: float = _x(_i0 + i)
		for k: int in _nx:
			var z: float = _x(_k0 + k)
			var col: PackedFloat32Array = field.column(field.near(field.cell_of(Vector2(x, z))), x, z)
			field.fill(col, x, z, _y(_j0), _ny, _vals, _idx(i, 0, k))


## Sommet du cube (i, j, k) (moyenne des points de passage sur ses arêtes), calculé à la demande.
func _vertex(i: int, j: int, k: int) -> int:
	var v: PackedFloat32Array = _v8
	for b: int in 8:
		v[b] = _vals[_idx(i + (b & 1), j + ((b >> 1) & 1), k + ((b >> 2) & 1))]
	var acc := Vector3.ZERO
	var cnt: int = 0
	for e: int in 12:
		var ea: int = EA[e]
		var eb: int = EB[e]
		var fa: float = v[ea]
		var fb: float = v[eb]
		if (fa < 0.0) == (fb < 0.0):
			continue
		acc += CORNERS[ea].lerp(CORNERS[eb], fa / (fa - fb))
		cnt += 1
	if cnt == 0:
		return -1
	var f: Vector3 = acc / float(cnt)
	var g := Vector3(
		lerpf(lerpf(v[1] - v[0], v[3] - v[2], f.y), lerpf(v[5] - v[4], v[7] - v[6], f.y), f.z),
		lerpf(lerpf(v[2] - v[0], v[3] - v[1], f.x), lerpf(v[6] - v[4], v[7] - v[5], f.x), f.z),
		lerpf(lerpf(v[4] - v[0], v[5] - v[1], f.x), lerpf(v[6] - v[2], v[7] - v[3], f.x), f.y))
	var id: int = verts.size()
	var pos := Vector3(_x(_i0 + i) + f.x * V, _y(_j0 + j) + f.y * V, _x(_k0 + k) + f.z * V)
	var cut: int = 0
	if clipped and clip.is_valid():
		var top: float = float(clip.call(pos.x, pos.z))
		if pos.y > top:
			pos.y = top
			cut = 1
	_cut.resize(verts.size())
	_cut.append(cut)
	verts.append(pos)
	normals.append(-g.normalized() if g.length_squared() > 1e-12 else Vector3.UP)
	return id


func _c(i: int, j: int, k: int) -> int:
	var ci: int = (i * (_nx - 1) + k) * (_ny - 1) + j
	var id: int = _cube[ci]
	if id < 0:
		id = _vertex(i, j, k)
		_cube[ci] = id
	return id


## Quadrilatères des arêtes possédées par la case (premier échantillon dans la case).
func _quads() -> void:
	# Hauteurs d'air de chaque colonne (bas, haut) : on ne parcourt que là où l'air est proche.
	var air_lo := PackedInt32Array()
	var air_hi := PackedInt32Array()
	air_lo.resize(_nx * _nx)
	air_hi.resize(_nx * _nx)
	for c: int in _nx * _nx:
		var lo: int = _ny
		var hi: int = -1
		var base: int = c * _ny
		for j: int in _ny:
			if _vals[base + j] < 0.0:
				lo = mini(lo, j)
				hi = j
		air_lo[c] = lo
		air_hi[c] = hi
	for i: int in range(1, _m + 1):
		for k: int in range(1, _m + 1):
			var j0: int = _ny
			var j1: int = -1
			for c: int in [i * _nx + k, (i + 1) * _nx + k, i * _nx + k + 1]:
				j0 = mini(j0, air_lo[c])
				j1 = maxi(j1, air_hi[c])
			if j1 < 0:
				continue
			for j: int in range(maxi(1, j0 - 1), mini(_ny - 1, j1 + 1)):
				var id0: int = _idx(i, j, k)
				var air: bool = _vals[id0] < 0.0
				if air != (_vals[id0 + _nx * _ny] < 0.0):
					_quad(_c(i, j - 1, k - 1), _c(i, j, k - 1), _c(i, j, k), _c(i, j - 1, k), Vector3(-1.0 if air else 1.0, 0.0, 0.0))
				if air != (_vals[id0 + 1] < 0.0):
					_quad(_c(i - 1, j, k - 1), _c(i, j, k - 1), _c(i, j, k), _c(i - 1, j, k), Vector3(0.0, -1.0 if air else 1.0, 0.0))
				if air != (_vals[id0 + _ny] < 0.0):
					_quad(_c(i - 1, j - 1, k), _c(i, j - 1, k), _c(i, j, k), _c(i - 1, j, k), Vector3(0.0, 0.0, -1.0 if air else 1.0))


func _quad(a: int, b: int, c: int, d: int, toward: Vector3) -> void:
	if a < 0 or b < 0 or c < 0 or d < 0:
		return
	var pa: Vector3 = verts[a]
	var pc: Vector3 = verts[c]
	# Au-dessus du terrain : face omise (sommets tous rabattus), sinon le bord suit le terrain.
	if _cut.size() == verts.size() and _cut[a] == 1 and _cut[b] == 1 and _cut[c] == 1 and _cut[d] == 1:
		return
	# Faces avant de Godot : normale = (a - c) x (a - b), à tourner vers l'air.
	var n: Vector3 = (pa - pc).cross(pa - verts[b]) + (pa - verts[d]).cross(pa - pc)
	if n.dot(toward) < 0.0:
		var t: int = b
		b = d
		d = t
	for k: int in [a, b, c, a, c, d]:
		indices.append(k)
		faces.append(verts[k])


## Sol du maillage (y) sous (x, z) (repère du réseau), cherché vers le bas depuis y_from sur
## reach m ; INF si rien. Maille un petit bloc autour de la verticale, exactement comme
## add_cell (même grille) : le résultat est celui du rendu et de la collision, là où le champ
## lisse diffère (pied des parois, chanfreiné par la grille). Vide les tableaux de sortie.
func floor_below(x: float, z: float, y_from: float, reach: float) -> float:
	verts.clear()
	normals.clear()
	indices.clear()
	faces.clear()
	_cut.clear()
	var gx: int = floori((x + net.cell * 0.5) / V - 0.5)
	var gz: int = floori((z + net.cell * 0.5) / V - 0.5)
	_m = PROBE
	_nx = PROBE + 2
	_i0 = gx - (PROBE >> 1)
	_k0 = gz - (PROBE >> 1)
	_j0 = floori((y_from - reach) / V) - 1
	_ny = ceili(y_from / V) + 1 - _j0 + 1
	_sample()
	_cube.resize((_nx - 1) * (_nx - 1) * (_ny - 1))
	_cube.fill(-1)
	_quads()
	var a := Vector3(x, y_from, z)
	var b := Vector3(x, y_from - reach, z)
	var best: float = -INF
	for t: int in range(0, faces.size(), 3):
		var h: Variant = Geometry3D.segment_intersects_triangle(a, b, faces[t], faces[t + 1], faces[t + 2])
		if h != null:
			best = maxf(best, (h as Vector3).y)
	return best if best > -INF else INF


## Résultat à garder (WorldMemo) ; les triangles de collision se déduisent des indices.
func arrays() -> Array:
	return [verts, normals, indices]


func restore(a: Array) -> void:
	verts = a[0]
	normals = a[1]
	indices = a[2]
	faces.resize(indices.size())
	for k: int in indices.size():
		faces[k] = verts[indices[k]]


## Maillage (null si vide).
func mesh(mat: Material) -> ArrayMesh:
	if indices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, mat)
	return m


## Forme de collision (mêmes faces).
func shape() -> ConcavePolygonShape3D:
	var s := ConcavePolygonShape3D.new()
	s.set_faces(faces)
	s.backface_collision = true
	return s
