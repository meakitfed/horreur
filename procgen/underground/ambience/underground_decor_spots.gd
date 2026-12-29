class_name UndergroundDecorSpots
extends RefCounted
## Emplacements du décor dans un réseau (repère du réseau, y = monde), mesurés sur le champ de terre
## (UndergroundField) : au sol contre une paroi (posé, jamais flottant ni dans la terre), sur une
## paroi, dans l'angle paroi-voûte. Tient la liste de ce qui est déjà posé et les chemins de
## marche (centre de case -> ouvertures, voies ferrées, caisses et wagonnets de l'habillage) pour
## que rien ne gêne le passage.

## Distance minimale entre le bord d'un objet et un chemin de marche (m) : rayon d'un agent + marge.
const PATH_CLEAR := 0.55
## Distance d'un objet à la voie ferrée (m).
const RAIL_CLEAR := 0.45
## Écart laissé entre un objet et la paroi (m).
const WALL_GAP := 0.06
## Sol accepté : pente maximale (degrés) et écart maximal de l'empreinte au plan (m).
const MAX_SLOPE := 16.0
const MAX_DEV := 0.05
## Écart toléré entre le sol du champ et celui du maillage sous un objet (m).
const MESH_TOL := 0.06
## Marche dans le champ : pas minimal et prudence du lancer de sphère (le bruit des parois rend
## la distance approximative).
const STEP_MIN := 0.05
const SAFETY := 0.6
const REACH := 7.0
const REFINE := 6

var net: UndergroundNetwork
var field: UndergroundField
var kit: UndergroundKit
## Chemins [a, b] (Vector3, repère du réseau) à garder libres, et leur dégagement.
var _paths: Array[PackedVector3Array] = []
var _path_clear := PackedFloat32Array()
## Obstacles : boîtes de l'habillage [Transform3D, taille] et objets posés [centre, rayon].
var _boxes: Array[Array] = []
var _taken: Array[Vector4] = []
var _probe: UndergroundSurface


func _init(p_net: UndergroundNetwork, p_field: UndergroundField, p_kit: UndergroundKit) -> void:
	net = p_net
	field = p_field
	kit = p_kit
	_probe = UndergroundSurface.new(field)
	_collect()


## Chemins de marche et obstacles de l'habillage (recalculés à l'identique, tirage par case).
func _collect() -> void:
	var half: float = net.cell * 0.5
	var dresser := UndergroundDresser.new(net, kit, field)
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if not UndergroundField.meshed(c):
			continue
		var w: Vector3 = walk(c)
		for s: int in 4:
			if c.mask & (1 << s) == 0:
				continue
			var nb: UndergroundNetwork.Cell = net.get_cell(at + UndergroundNetwork.DIRS[s])
			var b: Vector3
			if nb != null and UndergroundField.meshed(nb):
				b = walk(nb)
			else:
				var o: Vector2 = Vector2(UndergroundNetwork.DIRS[s]) * half
				var cc: Vector2 = net.cell_center(at)
				b = Vector3(cc.x + o.x, field.floor_at(c, o), cc.y + o.y)
			_add_path(w, b, PATH_CLEAR)
		var m: UndergroundModule = UndergroundModules.by_id(c.module)
		if m != null and m.rails and c.room_id < 0:
			var axis: int = c.rise_dir % 2 if c.is_slope() else (0 if c.mask == 5 else 1)
			var du := Vector2(UndergroundNetwork.DIRS[axis])
			var dv := Vector2(-du.y, du.x)
			var cc2: Vector2 = net.cell_center(at)
			var r0: Vector2 = cc2 - du * half - dv * UndergroundDresser.RAIL_OFFSET
			var r1: Vector2 = cc2 + du * half - dv * UndergroundDresser.RAIL_OFFSET
			_add_path(Vector3(r0.x, w.y, r0.y), Vector3(r1.x, w.y, r1.y), RAIL_CLEAR + UndergroundPlaceholders.GAUGE * 0.5)
		dresser.props.clear()
		dresser.instances.clear()
		dresser.dress(c)
		_boxes.append_array(dresser.props)


func _add_path(a: Vector3, b: Vector3, clear: float) -> void:
	_paths.append(PackedVector3Array([a, b]))
	_path_clear.append(clear)


## Point de passage d'une case, au sol.
func walk(c: UndergroundNetwork.Cell) -> Vector3:
	var q: Vector2 = field.walk_point(c)
	var cc: Vector2 = net.cell_center(c.at)
	return Vector3(cc.x + q.x, field.floor_at(c, q), cc.y + q.y)


## Distance (plan) du point p au chemin le plus proche, moins son dégagement (< 0 : sur le chemin).
func path_margin(p: Vector3) -> float:
	var best: float = INF
	var p2 := Vector2(p.x, p.z)
	for k: int in _paths.size():
		var a: Vector3 = _paths[k][0]
		var b: Vector3 = _paths[k][1]
		if absf(p.y - (a.y + b.y) * 0.5) > 2.5:
			continue
		var d: float = Geometry2D.get_closest_point_to_segment(p2, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p2)
		best = minf(best, d - _path_clear[k])
	return best


## Vrai si un disque (p, r) au sol est libre : hors chemins, hors caisses/wagonnets, hors décor posé.
func free_at(p: Vector3, r: float) -> bool:
	if path_margin(p) < r:
		return false
	for b: Array in _boxes:
		var xf: Transform3D = b[0]
		var size: Vector3 = b[1]
		var l: Vector3 = xf.affine_inverse() * p
		var dx: float = maxf(absf(l.x) - size.x * 0.5, 0.0)
		var dz: float = maxf(absf(l.z) - size.z * 0.5, 0.0)
		if absf(l.y) < size.y and Vector2(dx, dz).length() < r + 0.08:
			return false
	for t: Vector4 in _taken:
		if Vector3(t.x, t.y, t.z).distance_to(p) < r + t.w + 0.05:
			return false
	return true


func take(p: Vector3, r: float) -> void:
	_taken.append(Vector4(p.x, p.y, p.z, r))


## Vrai si un disque (p, r) touche un décor déjà posé.
func near_taken(p: Vector3, r: float) -> bool:
	for t: Vector4 in _taken:
		if Vector3(t.x, t.y, t.z).distance_to(p) < r + t.w:
			return true
	return false


## Premier point de la surface depuis p (dans l'air) dans la direction d ; INF en y si rien.
## Lancer de sphère sur le champ (distance signée, prudence SAFETY), puis dichotomie.
func march(p: Vector3, d: Vector3, reach: float = REACH) -> Vector3:
	var at: Callable = field.along(p, d)
	var v: float = at.call(0.0)
	if v >= 0.0:
		return Vector3(INF, INF, INF)
	var t: float = 0.0
	while t < reach:
		var next: float = minf(t + maxf(-v * SAFETY, STEP_MIN), reach)
		var nv: float = at.call(next)
		if nv >= 0.0:
			var a: float = t
			var b: float = next
			for _i: int in REFINE:
				var m: float = (a + b) * 0.5
				if float(at.call(m)) >= 0.0:
					b = m
				else:
					a = m
			return p + d * a
		if next >= reach:
			break
		t = next
		v = nv
	return Vector3(INF, INF, INF)


static func hit(p: Vector3) -> bool:
	return is_finite(p.x)


## Valeur du champ de terre en p (< 0 : dans l'air).
func value(p: Vector3) -> float:
	return field.value(p)


## Normale de la terre en p (vers l'air).
func normal(p: Vector3) -> Vector3:
	var e: float = 0.05
	var g := Vector3(
		field.value(p + Vector3(e, 0, 0)) - field.value(p - Vector3(e, 0, 0)),
		field.value(p + Vector3(0, e, 0)) - field.value(p - Vector3(0, e, 0)),
		field.value(p + Vector3(0, 0, e)) - field.value(p - Vector3(0, 0, e)))
	return -g.normalized() if g.length_squared() > 1e-12 else Vector3.UP


## Sol du maillage rendu sous (x, z) près de la hauteur y du champ : INF s'il s'en écarte de plus
## de MESH_TOL (pied de paroi chanfreiné, éboulis).
func mesh_floor(x: float, z: float, y: float) -> float:
	var ym: float = _probe.floor_below(x, z, y + 0.4, 0.9)
	return ym if not is_inf(ym) and absf(ym - y) <= MESH_TOL else INF


## Sol sous (x, z), cherché vers le bas depuis la hauteur y_from (dans l'air) ; INF si rien.
func floor_below(x: float, z: float, y_from: float) -> float:
	return vertical(x, z, y_from, -1.0, 3.0)


## Surface sur la verticale de (x, z) depuis y_from (dans l'air), vers le haut (dir = 1) ou le bas
## (-1) ; INF si rien. Une seule colonne du champ est calculée (moins cher que march).
func vertical(x: float, z: float, y_from: float, dir: float, reach: float) -> float:
	var col: PackedFloat32Array = field.column(field.near(field.cell_of(Vector2(x, z))), x, z)
	var v: float = field.at_y(col, x, y_from, z)
	if v >= 0.0:
		return INF
	var t: float = 0.0
	while t < reach:
		var next: float = minf(t + maxf(-v * SAFETY, STEP_MIN), reach)
		var nv: float = field.at_y(col, x, y_from + dir * next, z)
		if nv >= 0.0:
			var a: float = t
			var b: float = next
			for _i: int in REFINE:
				var m: float = (a + b) * 0.5
				if field.at_y(col, x, y_from + dir * m, z) >= 0.0:
					b = m
				else:
					a = m
			return y_from + dir * a
		if next >= reach:
			break
		t = next
		v = nv
	return INF


## Pose au sol en (x, z) près de la hauteur y_ref, empreinte de rayon r : renvoie [base, up] ou []
## si le sol est trop pentu ou trop bosselé, s'il n'y a pas assez d'air au-dessus (hauteur h).
func ground(x: float, z: float, y_ref: float, r: float, h: float) -> Array:
	var y0: float = floor_below(x, z, y_ref + 0.9)
	if is_inf(y0):
		return []
	var e: float = maxf(r, 0.12)
	var yx0: float = floor_below(x - e, z, y0 + 0.6)
	var yx1: float = floor_below(x + e, z, y0 + 0.6)
	var yz0: float = floor_below(x, z - e, y0 + 0.6)
	var yz1: float = floor_below(x, z + e, y0 + 0.6)
	for y: float in [yx0, yx1, yz0, yz1]:
		if is_inf(y):
			return []
	var up := Vector3(-(yx1 - yx0) / (2.0 * e), 1.0, -(yz1 - yz0) / (2.0 * e)).normalized()
	if rad_to_deg(up.angle_to(Vector3.UP)) > MAX_SLOPE:
		return []
	# Écart des quatre bords au plan passant par le centre.
	var base := Vector3(x, y0, z)
	for q: Vector3 in [Vector3(x - e, yx0, z), Vector3(x + e, yx1, z), Vector3(x, yz0, z - e), Vector3(x, yz1, z + e)]:
		if absf((q - base).dot(up)) > MAX_DEV:
			return []
	if field.value(base + up * maxf(h, 0.2)) >= 0.0 or field.value(base + up * 0.1) >= 0.0:
		return []
	# Le rendu (surface nets) chanfreine le pied des parois : sol du maillage, pas du champ.
	var ym: float = mesh_floor(x, z, y0)
	if is_inf(ym):
		return []
	base.y = ym
	return [base, up]


## Direction horizontale (repère du réseau) vers une paroi de la case : côtés fermés et côtés du
## passage pour une galerie, au hasard dans une salle.
func wall_dir(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> Vector3:
	var a: float
	if c.room_id >= 0:
		a = rng.randf() * TAU
	else:
		var dirs: Array[float] = []
		for s: int in 4:
			if c.mask & (1 << s) == 0:
				dirs.append(atan2(float(UndergroundNetwork.DIRS[s].y), float(UndergroundNetwork.DIRS[s].x)))
		if dirs.is_empty():
			dirs.append(rng.randf() * TAU)
		a = dirs[rng.randi_range(0, dirs.size() - 1)] + rng.randf_range(-0.45, 0.45)
	return Vector3(cos(a), 0.0, sin(a))


## Au sol contre une paroi, depuis le passage de la case c : [base, up, vers_paroi, dist_paroi] ou [].
func floor_by_wall(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator, r: float, h: float) -> Array:
	var w: Vector3 = walk(c)
	var d: Vector3 = wall_dir(c, rng)
	var wall: Vector3 = march(w + Vector3.UP * 0.4, d)
	if not hit(wall):
		return []
	var dist: float = Vector2(wall.x - w.x, wall.z - w.z).length()
	var t: float = dist - r - WALL_GAP
	while t > r:
		var p: Vector3 = w + d * t
		if path_margin(p) < r:
			return []
		var g: Array = ground(p.x, p.z, w.y + 0.3, r, h)
		if not g.is_empty() and free_at(g[0], r):
			return [g[0], g[1], d, dist - t]
		t -= 0.15
	return []


## Sur la paroi, à la hauteur hy au-dessus du sol : [point, normale] ou [] (pas un mur vertical).
func on_wall(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator, hy: float) -> Array:
	var w: Vector3 = walk(c)
	var d: Vector3 = wall_dir(c, rng)
	var p: Vector3 = march(w + Vector3.UP * hy, d)
	if not hit(p):
		return []
	var n: Vector3 = normal(p)
	if absf(n.y) > 0.55:
		return []
	for t: Vector4 in _taken:
		if Vector3(t.x, t.y, t.z).distance_to(p) < t.w + 0.3:
			return []
	return [p, n]


## Angle paroi-voûte : quatre coins d'une toile (sur la paroi puis sur la voûte), ou [].
func corner(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator, size: float) -> PackedVector3Array:
	var w: Vector3 = walk(c)
	var top: Vector3 = march(w + Vector3.UP * 1.0, Vector3.UP)
	if not hit(top):
		return PackedVector3Array()
	var d: Vector3 = wall_dir(c, rng)
	var wy: float = top.y - w.y - size * 0.55
	if wy < 1.2:
		return PackedVector3Array()
	var a: Vector3 = march(w + Vector3.UP * wy, d)
	if not hit(a):
		return PackedVector3Array()
	var n: Vector3 = normal(a)
	n.y = 0.0
	if n.length() < 0.3:
		return PackedVector3Array()
	n = n.normalized()
	var side: Vector3 = n.cross(Vector3.UP).normalized() * size * 0.5
	var out := PackedVector3Array()
	# Bord bas, sur la paroi ; bord haut, à la voûte, à size du mur.
	for sg: float in [-1.0, 1.0]:
		var q: Vector3 = march(a + n * 0.4 + side * sg, -n, 1.2)
		if not hit(q):
			return PackedVector3Array()
		out.append(q - n * 0.04)
	for sg: float in [1.0, -1.0]:
		var from: Vector3 = a + n * size * 0.8 + side * sg
		var q: Vector3 = march(from, Vector3.UP, 1.6)
		if not hit(q):
			return PackedVector3Array()
		out.append(q + Vector3.UP * 0.04)
	for t: Vector4 in _taken:
		if Vector3(t.x, t.y, t.z).distance_to(a) < t.w + size:
			return PackedVector3Array()
	return out
