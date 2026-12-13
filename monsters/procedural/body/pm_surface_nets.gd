class_name PMSurfaceNets
extends RefCounted
## Surface Nets à bande étroite sur un PMSdfField (phase 3).
## 1. Grille grossière de blocs (block_cells³ cellules) : chaque bloc garde la liste des éléments
##    dont la boîte le touche (tri par AABB) ; un bloc vide est dehors.
## 2. Un bloc n'est raffiné que si |d(centre)| < demi-diagonale × marge (bande étroite).
## 3. Dans ces blocs : un sommet par cellule traversée (moyenne des points de passage sur les
##    arêtes), un quadrilatère par arête de grille qui change de signe. Les valeurs de la grille et
##    les sommets des cellules voisines sont calculés à la demande : le maillage reste fermé même
##    si une cellule voisine tombe dans un bloc non raffiné.
## Ordre des triangles : horaire vu de l'extérieur (faces avant de Godot).

const UNSET := 1.0e20
## Coins d'une cellule (bit 0 = x, bit 1 = y, bit 2 = z) et ses 12 arêtes.
const EDGES: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]

var field: PMSdfField
var h: float = 0.02
var origin: Vector3 = Vector3.ZERO
var nx: int = 2
var ny: int = 2
var nz: int = 2
var bc: int = 4
var nbx: int = 1
var nby: int = 1
var nbz: int = 1
var lists: Array[PackedInt32Array] = []
var vals := PackedFloat32Array()
var cell_vid := PackedInt32Array()
var far_value: float = 1.0

## Résultat : sommets (espace squelette, au repos), normales (gradient), bloc de chaque sommet.
var positions := PackedVector3Array()
var normals := PackedVector3Array()
var vert_block := PackedInt32Array()
var indices := PackedInt32Array()
## Mesures (banc) : évaluations du champ, blocs raffinés.
var evals: int = 0
var active_blocks: int = 0


static func mesh(f: PMSdfField, t: PMMeshTuning) -> PMSurfaceNets:
	var sn := PMSurfaceNets.new()
	sn.field = f
	if f.elems.is_empty():
		return sn
	sn._setup_grid(t)
	sn._fill_block_lists()
	sn._scan(t)
	return sn


func _setup_grid(t: PMMeshTuning) -> void:
	h = field.cell
	var pad: float = float(t.padding_cells) * h
	var box: AABB = field.bounds.grow(pad)
	var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest / h > float(t.max_points_axis - 1):
		h = longest / float(t.max_points_axis - 1)
		box = field.bounds.grow(float(t.padding_cells) * h)
	origin = box.position
	nx = int(ceil(box.size.x / h)) + 1
	ny = int(ceil(box.size.y / h)) + 1
	nz = int(ceil(box.size.z / h)) + 1
	bc = maxi(t.block_cells, 1)
	nbx = maxi(int(ceil(float(nx - 1) / float(bc))), 1)
	nby = maxi(int(ceil(float(ny - 1) / float(bc))), 1)
	nbz = maxi(int(ceil(float(nz - 1) / float(bc))), 1)
	far_value = float(bc) * h
	vals.resize(nx * ny * nz)
	vals.fill(UNSET * 10.0)
	cell_vid.resize((nx - 1) * (ny - 1) * (nz - 1))
	cell_vid.fill(-1)


## Chaque élément s'inscrit dans les blocs que touche sa boîte (gonflée d'une cellule).
func _fill_block_lists() -> void:
	lists.resize(nbx * nby * nbz)
	for i: int in lists.size():
		lists[i] = PackedInt32Array()
	var bs: float = float(bc) * h
	for ei: int in field.elems.size():
		var box: AABB = field.elems[ei].box.grow(h)
		var lo: Vector3 = (box.position - origin) / bs
		var hi: Vector3 = (box.end - origin) / bs
		var x0: int = clampi(floori(lo.x), 0, nbx - 1)
		var x1: int = clampi(floori(hi.x), 0, nbx - 1)
		var y0: int = clampi(floori(lo.y), 0, nby - 1)
		var y1: int = clampi(floori(hi.y), 0, nby - 1)
		var z0: int = clampi(floori(lo.z), 0, nbz - 1)
		var z1: int = clampi(floori(hi.z), 0, nbz - 1)
		for bz: int in range(z0, z1 + 1):
			for by: int in range(y0, y1 + 1):
				for bx: int in range(x0, x1 + 1):
					var bi: int = bx + nbx * (by + nby * bz)
					var l: PackedInt32Array = lists[bi]
					l.append(ei)
					lists[bi] = l


func _scan(t: PMMeshTuning) -> void:
	var bs: float = float(bc) * h
	var reach: float = bs * sqrt(3.0) * 0.5 * t.block_margin
	for bz: int in nbz:
		for by: int in nby:
			for bx: int in nbx:
				var list: PackedInt32Array = lists[bx + nbx * (by + nby * bz)]
				if list.is_empty():
					continue
				var center: Vector3 = origin + Vector3(float(bx) + 0.5, float(by) + 0.5, float(bz) + 0.5) * bs
				evals += 1
				if absf(field.eval(center, list)) > reach:
					continue
				active_blocks += 1
				_scan_block(bx, by, bz)


## Arêtes dont le point de départ est un coin minimal de cellule du bloc.
func _scan_block(bx: int, by: int, bz: int) -> void:
	var x0: int = bx * bc
	var y0: int = by * bc
	var z0: int = bz * bc
	var x1: int = mini(x0 + bc, nx - 1)
	var y1: int = mini(y0 + bc, ny - 1)
	var z1: int = mini(z0 + bc, nz - 1)
	for iz: int in range(z0, z1):
		for iy: int in range(y0, y1):
			for ix: int in range(x0, x1):
				var v0: float = value(ix, iy, iz)
				var inside: bool = v0 < 0.0
				if (value(ix + 1, iy, iz) < 0.0) != inside and iy > 0 and iz > 0:
					_quad(0, ix, iy, iz, inside)
				if (value(ix, iy + 1, iz) < 0.0) != inside and iz > 0 and ix > 0:
					_quad(1, ix, iy, iz, inside)
				if (value(ix, iy, iz + 1) < 0.0) != inside and ix > 0 and iy > 0:
					_quad(2, ix, iy, iz, inside)


## Quadrilatère autour de l'arête (axe a) partant du point (ix, iy, iz). Cellules dans l'ordre
## (-,-), (+,-), (+,+), (-,+) dans le plan des deux autres axes (b, c) pris en ordre circulaire :
## anti-horaire vu depuis +a. Si l'extérieur est du côté +a, on parcourt à l'envers.
func _quad(a: int, ix: int, iy: int, iz: int, inside_at_start: bool) -> void:
	var q := PackedInt32Array()
	q.resize(4)
	if a == 0:      # b = y, c = z
		q[0] = vertex(ix, iy - 1, iz - 1)
		q[1] = vertex(ix, iy, iz - 1)
		q[2] = vertex(ix, iy, iz)
		q[3] = vertex(ix, iy - 1, iz)
	elif a == 1:    # b = z, c = x
		q[0] = vertex(ix - 1, iy, iz - 1)
		q[1] = vertex(ix - 1, iy, iz)
		q[2] = vertex(ix, iy, iz)
		q[3] = vertex(ix, iy, iz - 1)
	else:           # b = x, c = y
		q[0] = vertex(ix - 1, iy - 1, iz)
		q[1] = vertex(ix, iy - 1, iz)
		q[2] = vertex(ix, iy, iz)
		q[3] = vertex(ix - 1, iy, iz)
	if inside_at_start:
		var tmp: int = q[1]
		q[1] = q[3]
		q[3] = tmp
	# Découpe selon la diagonale la plus courte (l'ordre circulaire, donc l'orientation, est gardé).
	if positions[q[0]].distance_squared_to(positions[q[2]]) <= positions[q[1]].distance_squared_to(positions[q[3]]):
		indices.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	else:
		indices.append_array([q[1], q[2], q[3], q[1], q[3], q[0]])


## Valeur du champ au point de grille (calculée à la demande, puis gardée).
func value(ix: int, iy: int, iz: int) -> float:
	var idx: int = ix + nx * (iy + ny * iz)
	var v: float = vals[idx]
	if v < UNSET:
		return v
	var bx: int = mini(ix / bc, nbx - 1)
	var by: int = mini(iy / bc, nby - 1)
	var bz: int = mini(iz / bc, nbz - 1)
	var list: PackedInt32Array = lists[bx + nbx * (by + nby * bz)]
	if list.is_empty():
		v = far_value
	else:
		evals += 1
		v = field.eval(origin + Vector3(float(ix), float(iy), float(iz)) * h, list)
	vals[idx] = v
	return v


## Sommet de la cellule (coin minimal ix, iy, iz), créé à la demande.
func vertex(ix: int, iy: int, iz: int) -> int:
	var ci: int = ix + (nx - 1) * (iy + (ny - 1) * iz)
	var vid: int = cell_vid[ci]
	if vid >= 0:
		return vid
	var c := PackedFloat32Array()
	c.resize(8)
	for k: int in 8:
		c[k] = value(ix + (k & 1), iy + ((k >> 1) & 1), iz + ((k >> 2) & 1))
	var sum := Vector3.ZERO
	var count: int = 0
	for e: int in 12:
		var k0: int = EDGES[e * 2]
		var k1: int = EDGES[e * 2 + 1]
		var a: float = c[k0]
		var b: float = c[k1]
		if (a < 0.0) == (b < 0.0):
			continue
		var s: float = a / (a - b)
		var p0 := Vector3(float(k0 & 1), float((k0 >> 1) & 1), float((k0 >> 2) & 1))
		var p1 := Vector3(float(k1 & 1), float((k1 >> 1) & 1), float((k1 >> 2) & 1))
		sum += p0.lerp(p1, s)
		count += 1
	var l: Vector3 = sum / float(count) if count > 0 else Vector3.ONE * 0.5
	# Gradient de l'interpolation trilinéaire au point du sommet.
	var u: float = l.x
	var v: float = l.y
	var w: float = l.z
	var g := Vector3(
			(1.0 - v) * (1.0 - w) * (c[1] - c[0]) + v * (1.0 - w) * (c[3] - c[2]) + (1.0 - v) * w * (c[5] - c[4]) + v * w * (c[7] - c[6]),
			(1.0 - u) * (1.0 - w) * (c[2] - c[0]) + u * (1.0 - w) * (c[3] - c[1]) + (1.0 - u) * w * (c[6] - c[4]) + u * w * (c[7] - c[5]),
			(1.0 - u) * (1.0 - v) * (c[4] - c[0]) + u * (1.0 - v) * (c[5] - c[1]) + (1.0 - u) * v * (c[6] - c[2]) + u * v * (c[7] - c[3]))
	vid = positions.size()
	positions.append(origin + (Vector3(float(ix), float(iy), float(iz)) + l) * h)
	normals.append(g.normalized() if g.length_squared() > 1e-20 else Vector3.ZERO)
	vert_block.append(mini(ix / bc, nbx - 1) + nbx * (mini(iy / bc, nby - 1) + nby * mini(iz / bc, nbz - 1)))
	cell_vid[ci] = vid
	return vid


## Normales nulles (gradient plat) : remplacées par la moyenne des normales de faces.
func fix_normals() -> void:
	var missing: bool = false
	for n: Vector3 in normals:
		if n == Vector3.ZERO:
			missing = true
			break
	if not missing:
		return
	var acc := PackedVector3Array()
	acc.resize(positions.size())
	acc.fill(Vector3.ZERO)
	for i: int in range(0, indices.size(), 3):
		var a: Vector3 = positions[indices[i]]
		var fn: Vector3 = (positions[indices[i + 2]] - a).cross(positions[indices[i + 1]] - a)
		for j: int in 3:
			acc[indices[i + j]] += fn
	for i: int in normals.size():
		if normals[i] == Vector3.ZERO:
			normals[i] = acc[i].normalized() if acc[i].length_squared() > 1e-20 else Vector3.UP


## Valeur du champ en un point quelconque (trilinéaire sur la grille, calculée à la demande).
func sample(p: Vector3) -> float:
	var l: Vector3 = (p - origin) / h
	if l.x < 0.0 or l.y < 0.0 or l.z < 0.0 or l.x > float(nx - 1) or l.y > float(ny - 1) or l.z > float(nz - 1):
		return far_value
	var ix: int = mini(int(l.x), nx - 2)
	var iy: int = mini(int(l.y), ny - 2)
	var iz: int = mini(int(l.z), nz - 2)
	var fx: float = l.x - float(ix)
	var fy: float = l.y - float(iy)
	var fz: float = l.z - float(iz)
	var c00: float = lerpf(value(ix, iy, iz), value(ix + 1, iy, iz), fx)
	var c10: float = lerpf(value(ix, iy + 1, iz), value(ix + 1, iy + 1, iz), fx)
	var c01: float = lerpf(value(ix, iy, iz + 1), value(ix + 1, iy, iz + 1), fx)
	var c11: float = lerpf(value(ix, iy + 1, iz + 1), value(ix + 1, iy + 1, iz + 1), fx)
	return lerpf(lerpf(c00, c10, fy), lerpf(c01, c11, fy), fz)


## Éléments proches d'un sommet (liste de son bloc).
func list_of_vertex(v: int) -> PackedInt32Array:
	return lists[vert_block[v]]
