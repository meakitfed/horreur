class_name PlacementArea
extends RefCounted
## Aire rectangulaire bordée de quatre murs (une pièce, une cour...) où des PlacementRule posent
## des objets. Elle tient les zones interdites et occupées et valide chaque pose :
## - rien de solide dans une zone de dégagement (portes) ;
## - rien de haut devant une fenêtre ;
## - pas de chevauchement ;
## - après chaque objet solide, un remplissage sur grille vérifie que toutes les entrées restent
##   reliées pour un marcheur de rayon walker_radius.
## Faces des murs : 0 = mur -Z, 1 = mur +Z, 2 = mur -X, 3 = mur +X. Plan : Vector2(x, z).

## Intérieur utile (faces des murs).
var inner := Rect2()
var floor_y: float = 0.0
var ceiling_y: float = 2.5
## Par face : ouvertures Vector2(u0, u1).
var wall_openings: Array[Array] = [[], [], [], []]
## Zones où rien de solide ne se pose (dégagement des portes, trous du sol...).
var keepouts: Array[Rect2] = []
## Zones devant les fenêtres : rien de plus haut que tall_height.
var window_zones: Array[Rect2] = []
## Points d'entrée (devant les portes) qui doivent rester reliés.
var entries: Array[Vector2] = []
## Empreintes occupées : solides (collision), hautes (masquent un mur), souples (sans collision).
var solids: Array[Rect2] = []
var tall: Array[Rect2] = []
var softs: Array[Rect2] = []
## Plateaux où poser de petits objets : Rect2 + hauteur (voir add_surface).
var surfaces: Array[Rect2] = []
var surface_heights: PackedFloat32Array = PackedFloat32Array()
var surface_owners: Array[StringName] = []
## Objets posés sur autre chose (piles, plateaux) et hauteur de leur base.
var elevated: Array[Rect2] = []
var elevated_y: PackedFloat32Array = PackedFloat32Array()
## Trous du sol (add_hole) : ni objet, ni passage.
var holes: Array[Rect2] = []

var tall_height: float = 0.95
## Rayon gardé libre pour relier les entrées, et pas de la grille de vérification.
var walker_radius: float = 0.4
var nav_cell: float = 0.15
## Surface libre minimale gardée pour circuler (m²), plafonnée au quart de l'aire.
var min_free_area: float = 1.5


func side_range(side: int) -> Vector2:
	var r: Rect2 = inner
	return Vector2(r.position.x, r.end.x) if side < 2 else Vector2(r.position.y, r.end.y)


## Point à la distance depth de la face, à la position u le long de la face.
func wall_point(side: int, u: float, depth: float) -> Vector2:
	var r: Rect2 = inner
	match side:
		0:
			return Vector2(u, r.position.y + depth)
		1:
			return Vector2(u, r.end.y - depth)
		2:
			return Vector2(r.position.x + depth, u)
	return Vector2(r.end.x - depth, u)


## Bande le long d'une face, de u0 à u1, sur depth vers l'intérieur.
func zone(side: int, u0: float, u1: float, depth: float) -> Rect2:
	var a: Vector2 = wall_point(side, u0, 0.0)
	var b: Vector2 = wall_point(side, u1, depth)
	return Rect2(a.min(b), (b - a).abs())


## Normale (vers l'intérieur) d'une face.
static func side_normal(side: int) -> Vector2:
	match side:
		0:
			return Vector2(0.0, 1.0)
		1:
			return Vector2(0.0, -1.0)
		2:
			return Vector2(1.0, 0.0)
	return Vector2(-1.0, 0.0)


## Rotation Y qui tourne la face avant (+Z) d'un objet vers l'intérieur depuis cette face.
static func side_yaw(side: int) -> float:
	match side:
		0:
			return 0.0
		1:
			return PI
		2:
			return PI * 0.5
	return -PI * 0.5


## Face la plus longue sans ouverture (ou la moins percée), avec un peu de hasard.
func longest_free_side(rng: RandomNumberGenerator) -> int:
	var best: int = -1
	var best_score: float = -INF
	for side: int in 4:
		var rr: Vector2 = side_range(side)
		var score: float = rr.y - rr.x - float(wall_openings[side].size()) * 1.5 + rng.randf() * 0.8
		if score > best_score:
			best_score = score
			best = side
	return best


## Taille (x, y, z) de la boîte englobante d'une boîte de taille size tournée par basis.
static func rotated_size(size: Vector3, basis: Basis) -> Vector3:
	var a: Basis = Basis(basis.x.abs(), basis.y.abs(), basis.z.abs())
	return a * size


## Empreinte au sol d'une pose (objet de taille locale size).
func footprint(p: Placement, size: Vector3) -> Rect2:
	var s: Vector3 = rotated_size(size, p.basis())
	return Rect2(p.center - Vector2(s.x, s.z) * 0.5, Vector2(s.x, s.z))


## Vrai si la pose d'un objet posé au sol est valide (sans rien enregistrer).
func can_place(p: Placement, size: Vector3, solid: bool) -> bool:
	if p.mounted:
		return can_mount(p.side, p.u, size)
	var foot: Rect2 = footprint(p, size)
	var height: float = rotated_size(size, p.basis()).y
	if not inner.grow(-0.01).encloses(foot):
		return false
	if not is_nan(p.base_y):
		# Posé sur autre chose (pile, plateau) : seulement les autres objets surélevés.
		for k: int in elevated.size():
			if absf(elevated_y[k] - p.base_y) < 0.05 and elevated[k].intersects(foot):
				return false
		return true
	for z: Rect2 in keepouts:
		if z.intersects(foot):
			return false
	if height > tall_height:
		for z: Rect2 in window_zones:
			if z.intersects(foot):
				return false
	for r: Rect2 in solids:
		if r.grow(0.04).intersects(foot):
			return false
	for r: Rect2 in softs:
		if r.grow(0.02).intersects(foot):
			return false
	if solid:
		solids.append(foot)
		var ok: bool = navigable()
		solids.pop_back()
		return ok
	return true


## Objet accroché au mur sur la face side, centré en u : pas d'ouverture derrière, pas de
## meuble haut devant, pas d'autre objet accroché à côté.
func can_mount(side: int, u: float, size: Vector3) -> bool:
	var u0: float = u - size.x * 0.5 - 0.1
	var u1: float = u + size.x * 0.5 + 0.1
	var rr: Vector2 = side_range(side)
	if u0 < rr.x - 0.1 or u1 > rr.y + 0.1:
		return false
	for iv: Vector2 in wall_openings[side]:
		if iv.y > u0 and iv.x < u1:
			return false
	var strip: Rect2 = zone(side, u0, u1, 0.6)
	for r: Rect2 in tall:
		if r.intersects(strip):
			return false
	var thin: Rect2 = zone(side, u0, u1, 0.05)
	for r: Rect2 in softs:
		if r.intersects(thin):
			return false
	return true


## Enregistre une pose acceptée (renseigne p.foot, p.top_y et p.size).
func commit(p: Placement, size: Vector3, solid: bool) -> void:
	p.size = size
	if p.mounted:
		var u0: float = p.u - size.x * 0.5
		var u1: float = p.u + size.x * 0.5
		p.foot = zone(p.side, u0, u1, 0.03)
		p.top_y = floor_y + p.mount_height + size.y * 0.5
		softs.append(p.foot)
		return
	var foot: Rect2 = footprint(p, size)
	var s: Vector3 = rotated_size(size, p.basis())
	p.foot = foot
	var base: float = floor_y if is_nan(p.base_y) else p.base_y
	p.top_y = base + s.y
	if not is_nan(p.base_y):
		elevated.append(foot)
		elevated_y.append(p.base_y)
		return
	if solid:
		solids.append(foot)
		if s.y > tall_height:
			tall.append(foot)
	else:
		softs.append(foot)


## Plateau horizontal (dessus d'un meuble...) où l'on pourra poser de petits objets.
func add_surface(rect: Rect2, y: float, owner: StringName) -> void:
	surfaces.append(rect)
	surface_heights.append(y)
	surface_owners.append(owner)


## Remplissage sur grille : toutes les entrées restent reliées et il reste de quoi circuler.
func navigable() -> bool:
	if entries.is_empty():
		return true
	var r: Rect2 = inner
	var nx: int = maxi(1, floori(r.size.x / nav_cell))
	var nz: int = maxi(1, floori(r.size.y / nav_cell))
	var free := PackedByteArray()
	free.resize(nx * nz)
	var inflated: Array[Rect2] = []
	for s: Rect2 in solids:
		inflated.append(s.grow(walker_radius))
	for k: Rect2 in keepouts_blocking():
		inflated.append(k)
	var walk: Rect2 = r.grow(-walker_radius)
	for j: int in nz:
		for i: int in nx:
			var q := Vector2(r.position.x + (i + 0.5) * nav_cell, r.position.y + (j + 0.5) * nav_cell)
			var ok: bool = walk.has_point(q)
			if ok:
				for s: Rect2 in inflated:
					if s.has_point(q):
						ok = false
						break
			free[j * nx + i] = 1 if ok else 0
	var starts: Array[int] = []
	for e: Vector2 in entries:
		var i: int = clampi(floori((e.x - r.position.x) / nav_cell), 0, nx - 1)
		var j: int = clampi(floori((e.y - r.position.y) / nav_cell), 0, nz - 1)
		var idx: int = j * nx + i
		if free[idx] == 0:
			return false
		starts.append(idx)
	var seen := PackedByteArray()
	seen.resize(nx * nz)
	var stack: Array[int] = [starts[0]]
	seen[starts[0]] = 1
	var count: int = 0
	while not stack.is_empty():
		var cur: int = stack.pop_back()
		count += 1
		var ci: int = cur % nx
		var cj: int = floori(float(cur) / float(nx))
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ni: int = ci + d.x
			var nj: int = cj + d.y
			if ni < 0 or nj < 0 or ni >= nx or nj >= nz:
				continue
			var n: int = nj * nx + ni
			if free[n] == 1 and seen[n] == 0:
				seen[n] = 1
				stack.append(n)
	for idx: int in starts:
		if seen[idx] == 0:
			return false
	return count * nav_cell * nav_cell >= minf(min_free_area, r.get_area() * 0.25)


## Zones interdites qui bloquent aussi la circulation (trous du sol, add_hole). Les
## dégagements de portes restent franchissables.
func keepouts_blocking() -> Array[Rect2]:
	return holes


func add_hole(r: Rect2) -> void:
	holes.append(r)
	keepouts.append(r)
