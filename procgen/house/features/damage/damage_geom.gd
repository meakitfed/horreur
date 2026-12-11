class_name DamageGeom
extends HouseMeshBatch
## Lot de maillage des dégâts (HouseMeshBatch + triangles lissés) et fabrique de géométrie :
## contours déchiquetés, anneaux et chants épais (plancher, mur, toit vus en coupe), solives,
## chevrons, planches et lattes cassées, gravats. Tout se fait dans un repère plan (Frame) :
## les mêmes fonctions servent aux sols, plafonds, murs et pans de toit.
## Matériaux en projection triplanaire monde (pas d'UV à soigner).

## Écart des solives (le long de x) et décalage commun à toutes les maisons.
const JOIST_STEP := 0.4
const JOIST_OFFSET := 0.13
## Écart des chevrons d'un toit (le long du faîtage).
const RAFTER_STEP := 0.6


## Repère d'un plan : point = o + ax * p.x + ay * p.y + n * décalage.
class Frame:
	var o := Vector3.ZERO
	var ax := Vector3.RIGHT
	var ay := Vector3.BACK
	var n := Vector3.UP

	func _init(p_o: Vector3, p_ax: Vector3, p_ay: Vector3, p_n: Vector3) -> void:
		o = p_o
		ax = p_ax
		ay = p_ay
		n = p_n

	func at(p: Vector2, off: float = 0.0) -> Vector3:
		return o + ax * p.x + ay * p.y + n * off


# ---------------------------------------------------------------------------
# Matériaux communs (partagés par HouseMaterials)
# ---------------------------------------------------------------------------

static var _mats: Dictionary = {}


static func _m(key: String, tint: Color = Color.WHITE) -> Material:
	var m: Material = _mats.get(key)
	if m == null:
		m = HouseMaterials.resolve(key, tint)
		_mats[key] = m
	return m


static func wood_dark() -> Material:
	return _m("planks_dark", Color(0.55, 0.5, 0.45))


static func wood() -> Material:
	return _m("cat:weathered_planks")


static func lath() -> Material:
	return _m("cat:lath_exposed")


static func plaster() -> Material:
	return _m("cat:white_rough_plaster")


static func rubble_mat() -> Material:
	return _m("cat:rubble")


static func brick() -> Material:
	return _m("cat:wall_bricks_plaster")


static var _dark: Dictionary = {}


## Version assombrie (bois pourri, humide) d'un matériau, partagée.
static func darker(mat: Material, k: float = 0.78) -> Material:
	if not mat is BaseMaterial3D:
		return mat
	var key: String = "%d|%.2f" % [mat.get_instance_id(), k]
	if _dark.has(key):
		return _dark[key]
	var m: BaseMaterial3D = (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
	var c: Color = m.albedo_color
	m.albedo_color = Color(c.r * k, c.g * k * 0.98, c.b * k * 0.95, c.a)
	_dark[key] = m
	return m


# ---------------------------------------------------------------------------
# Repères
# ---------------------------------------------------------------------------

static func floor_frame(y: float, up: bool) -> Frame:
	return Frame.new(Vector3(0.0, y, 0.0), Vector3.RIGHT, Vector3.BACK, Vector3.UP if up else Vector3.DOWN)


## Face side d'un mur : p.x = u le long du mur, p.y = hauteur absolue (repère de la maison).
static func wall_frame(w: HouseWall, side: int) -> Frame:
	return Frame.new(w.point(0.0, w.face_p(side), 0.0), w.u_axis(), Vector3.UP, w.normal(side))


## Pan de toit : p.x le long du faîtage, p.y distance depuis le faîtage ; dessus (tuiles) ou
## dessous (voligeage) de la couverture d'épaisseur thickness.
static func roof_frame(ctx: HouseContext, slope: SurfaceRegion, thickness: float, top: bool) -> Frame:
	var rb: HousePlan.RoofBlock = ctx.plan.roofs[slope.roof_block]
	var a: float = atan(rb.slope)
	var o: Vector3 = ctx.roof_point(slope, 0.0, 0.0)
	var ax: Vector3 = ctx.roof_point(slope, 1.0, 0.0) - o
	var ay: Vector3 = ctx.roof_point(slope, 0.0, 1.0) - o
	var across: Vector3 = (Vector3.BACK if rb.ridge_along_x else Vector3.RIGHT) * slope.roof_side
	var n_top: Vector3 = (Vector3.UP * cos(a) + across * sin(a)).normalized()
	if top:
		return Frame.new(o + Vector3(0.0, thickness / cos(a), 0.0), ax, ay, n_top)
	return Frame.new(o, ax, ay, -n_top)


# ---------------------------------------------------------------------------
# Contours
# ---------------------------------------------------------------------------

## Contour déchiqueté d'un trou rectangulaire : [bord du rectangle, contour intérieur], points
## appariés (le bord à la position i est repoussé vers l'intérieur d'une profondeur bruitée entre
## dmin et dmax). edge_scale : multiplicateur de profondeur par bord (bas y0, droite x1, haut y1,
## gauche x0) ; 0 = bord net (bas d'une brèche au ras du sol).
static func jagged(rect: Rect2, rng: RandomNumberGenerator, dmin: float, dmax: float, step: float,
		edge_scale: PackedFloat32Array = PackedFloat32Array([1, 1, 1, 1])) -> Array[PackedVector2Array]:
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var inward: Array[Vector2] = [Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]
	var max_d: float = minf(rect.size.x, rect.size.y) * 0.42
	var ph1: float = rng.randf_range(0.0, TAU)
	var ph2: float = rng.randf_range(0.0, TAU)
	var f1: float = rng.randf_range(4.0, 7.0)
	var f2: float = rng.randf_range(11.0, 19.0)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var s: float = 0.0
	for e: int in 4:
		var a: Vector2 = corners[e]
		var b: Vector2 = corners[(e + 1) % 4]
		var length: float = a.distance_to(b)
		var n_seg: int = maxi(1, ceili(length / step))
		for k: int in n_seg:
			var t: float = float(k) / n_seg
			var p: Vector2 = a.lerp(b, t)
			var dir: Vector2 = inward[e]
			var scale: float = edge_scale[e]
			if k == 0:
				var prev: int = (e + 3) % 4
				dir = inward[e] * edge_scale[e] + inward[prev] * edge_scale[prev]
				scale = 1.0
			var noise: float = 0.5 + 0.32 * sin(s * f1 + ph1) + 0.18 * sin(s * f2 + ph2)
			var d: float = lerpf(dmin, dmax, clampf(noise + rng.randf_range(-0.2, 0.2), 0.0, 1.0))
			d = clampf(d, 0.004, max_d)
			outer.append(p)
			inner.append(p + dir * d * scale)
			s += length / n_seg
	return [outer, inner]


## Contour fermé irrégulier (tache, éclat) autour de center, rayons radii.
static func blob(center: Vector2, radii: Vector2, rng: RandomNumberGenerator, count: int = 18, rough: float = 0.25) -> PackedVector2Array:
	var out := PackedVector2Array()
	var ph1: float = rng.randf_range(0.0, TAU)
	var ph2: float = rng.randf_range(0.0, TAU)
	for i: int in count:
		var a: float = TAU * i / count
		var k: float = 1.0 + rough * (0.6 * sin(a * 3.0 + ph1) + 0.4 * sin(a * 7.0 + ph2)) + rng.randf_range(-rough, rough) * 0.5
		out.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y) * maxf(k, 0.3))
	return out


## Contour poussé vers center (ou repoussé si amount < 0) d'une distance amount.
static func shrink(pts: PackedVector2Array, center: Vector2, amount: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		var d: Vector2 = center - p
		var l: float = d.length()
		out.append(p + d / maxf(l, 0.001) * minf(amount, l * 0.9))
	return out


# ---------------------------------------------------------------------------
# Surfaces
# ---------------------------------------------------------------------------

## Triangle avec une normale par sommet (surfaces courbes).
func tri_smooth(mat: Material, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var st: SurfaceTool = _tool(mat)
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var tv: Vector3 = b
		b = c
		c = tv
		var tn: Vector3 = nb
		nb = nc
		nc = tn
	for k: int in 3:
		var v: Vector3 = [a, b, c][k]
		var n: Vector3 = [na, nb, nc][k]
		st.set_normal(n)
		st.set_uv(_uv(v, n))
		st.add_vertex(v)


## Anneau entre deux contours appariés, dans le plan f (décalé de off le long de sa normale).
func ring(mat: Material, f: Frame, outer: PackedVector2Array, inner: PackedVector2Array, off: float) -> void:
	var n: int = outer.size()
	for i: int in n:
		var j: int = (i + 1) % n
		var a: Vector3 = f.at(outer[i], off)
		var b: Vector3 = f.at(outer[j], off)
		var c: Vector3 = f.at(inner[j], off)
		var d: Vector3 = f.at(inner[i], off)
		if a.is_equal_approx(d) and b.is_equal_approx(c):
			continue
		tri(mat, a, b, c, f.n)
		tri(mat, a, c, d, f.n)


## Anneau dont le bord extérieur est décalé de off_out et l'intérieur de off_in (bord d'enduit).
func ring_slanted(mat: Material, f: Frame, outer: PackedVector2Array, inner: PackedVector2Array, off_out: float, off_in: float) -> void:
	var n: int = outer.size()
	for i: int in n:
		var j: int = (i + 1) % n
		var a: Vector3 = f.at(outer[i], off_out)
		var b: Vector3 = f.at(outer[j], off_out)
		var c: Vector3 = f.at(inner[j], off_in)
		var d: Vector3 = f.at(inner[i], off_in)
		tri(mat, a, b, c, f.n)
		tri(mat, a, c, d, f.n)


## Éventail plein (contour étoilé autour de center).
func fan(mat: Material, f: Frame, center: Vector2, pts: PackedVector2Array, off: float) -> void:
	var c: Vector3 = f.at(center, off)
	for i: int in pts.size():
		tri(mat, c, f.at(pts[i], off), f.at(pts[(i + 1) % pts.size()], off), f.n)


## Chant épais le long d'un contour, du plan fa (décalé offa) au plan fb (décalé offb), en couches
## [matériau, début, fin] (0 = côté fa, 1 = côté fb). Faces tournées vers center (vers le trou).
func band(layers: Array, pts: PackedVector2Array, fa: Frame, offa: float, fb: Frame, offb: float, center: Vector2) -> void:
	var n: int = pts.size()
	var ca: Vector3 = fa.at(center, offa)
	for i: int in n:
		var j: int = (i + 1) % n
		var a0: Vector3 = fa.at(pts[i], offa)
		var a1: Vector3 = fa.at(pts[j], offa)
		var b0: Vector3 = fb.at(pts[i], offb)
		var b1: Vector3 = fb.at(pts[j], offb)
		var nrm: Vector3 = (a1 - a0).cross(b0 - a0)
		if nrm.length_squared() < 1e-10:
			continue
		nrm = nrm.normalized()
		if nrm.dot(ca - a0) < 0.0:
			nrm = -nrm
		for layer: Array in layers:
			var t0: float = layer[1]
			var t1: float = layer[2]
			quad(layer[0] as Material, a0.lerp(b0, t0), a1.lerp(b1, t0), a1.lerp(b1, t1), a0.lerp(b0, t1), nrm)


## Surface bosselée (affaissement) sur rect, à la hauteur y, enfoncée vers le bas de depth au plus
## (nulle sur les bords). up : normale vers le haut (sol) ou le bas (plafond). Renvoie les
## triangles (pour une collision ConcavePolygonShape3D).
func dent(mat: Material, rect: Rect2, y: float, depth: float, up: bool, div: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var c := Vector2(rng.randf_range(0.35, 0.65), rng.randf_range(0.35, 0.65))
	var ph: float = rng.randf_range(0.0, TAU)
	var h: Callable = func(u: float, v: float) -> float:
		var pu: float = pow(sin(PI * pow(u, log(0.5) / log(c.x))), 1.4)
		var pv: float = pow(sin(PI * pow(v, log(0.5) / log(c.y))), 1.4)
		var wob: float = 1.0 + 0.12 * sin(u * 9.0 + ph) * sin(v * 7.0 - ph)
		return y - depth * pu * pv * wob
	var nx: int = maxi(2, roundi(div * rect.size.x / maxf(rect.size.x, rect.size.y)))
	var nz: int = maxi(2, roundi(div * rect.size.y / maxf(rect.size.x, rect.size.y)))
	var pts: Array[Vector3] = []
	for j: int in nz + 1:
		for i: int in nx + 1:
			var u: float = float(i) / nx
			var v: float = float(j) / nz
			pts.append(Vector3(rect.position.x + u * rect.size.x, h.call(u, v), rect.position.y + v * rect.size.y))
	var nrms: Array[Vector3] = []
	var sgn: float = 1.0 if up else -1.0
	for j: int in nz + 1:
		for i: int in nx + 1:
			var l: Vector3 = pts[j * (nx + 1) + maxi(i - 1, 0)]
			var r: Vector3 = pts[j * (nx + 1) + mini(i + 1, nx)]
			var d: Vector3 = pts[maxi(j - 1, 0) * (nx + 1) + i]
			var t: Vector3 = pts[mini(j + 1, nz) * (nx + 1) + i]
			nrms.append((t - d).cross(r - l).normalized() * sgn)
	var faces := PackedVector3Array()
	for j: int in nz:
		for i: int in nx:
			var k0: int = j * (nx + 1) + i
			var k1: int = k0 + 1
			var k2: int = k0 + nx + 1
			var k3: int = k2 + 1
			tri_smooth(mat, pts[k0], pts[k1], pts[k3], nrms[k0], nrms[k1], nrms[k3])
			tri_smooth(mat, pts[k0], pts[k3], pts[k2], nrms[k0], nrms[k3], nrms[k2])
			faces.append_array(PackedVector3Array([pts[k0], pts[k1], pts[k3], pts[k0], pts[k3], pts[k2]]))
	return faces


# ---------------------------------------------------------------------------
# Maillages gabarits (ajout natif par SurfaceTool.append_from : rapide)
# ---------------------------------------------------------------------------

static var _unit_box: ArrayMesh
static var _chunks: Array[ArrayMesh] = []


## Boîte (comme HouseMeshBatch.box_xf) ajoutée d'un bloc à partir d'un cube unité.
func box_xf(mat: Material, xf: Transform3D, size: Vector3) -> void:
	if size.x <= 0.0001 or size.y <= 0.0001 or size.z <= 0.0001:
		return
	_tool(mat).append_from(unit_box(), 0, Transform3D(xf.basis * Basis.from_scale(size), xf.origin))


## Ajoute un maillage gabarit transformé.
func mesh_at(mat: Material, mesh: Mesh, xf: Transform3D) -> void:
	_tool(mat).append_from(mesh, 0, xf)


static func unit_box() -> ArrayMesh:
	if _unit_box == null:
		var b := BoxMesh.new()
		b.size = Vector3.ONE
		_unit_box = ArrayMesh.new()
		_unit_box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.get_mesh_arrays())
	return _unit_box


## Éclat de gravats (polyèdre irrégulier de taille ~1, facettes vives), variante i.
static func chunk(i: int) -> ArrayMesh:
	if _chunks.is_empty():
		for v: int in 4:
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			var arrays: Array = b.get_mesh_arrays()
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k: int in idx:
				var p: Vector3 = verts[k]
				# Même décalage pour une même position (sommets dupliqués aux arêtes) : pas de fente.
				var h: int = hash(Vector3i(roundi(p.x * 4.0), roundi(p.y * 4.0), roundi(p.z * 4.0))) ^ (v * 7919)
				var r := RandomNumberGenerator.new()
				r.seed = h
				var q: Vector3 = p * Vector3(r.randf_range(0.6, 1.25), r.randf_range(0.6, 1.25), r.randf_range(0.6, 1.25))
				st.set_uv(Vector2(q.x + q.z, q.y))
				st.add_vertex(q)
			st.generate_normals()
			_chunks.append(st.commit())
	return _chunks[i % _chunks.size()]


# ---------------------------------------------------------------------------
# Pièces de bois, gravats
# ---------------------------------------------------------------------------

## Pièce de section (width × thick) de a à b ; up : sens de l'épaisseur.
func stick(mat: Material, a: Vector3, b: Vector3, width: float, thick: float, up: Vector3 = Vector3.UP) -> void:
	var x: Vector3 = b - a
	var length: float = x.length()
	if length < 0.01:
		return
	x /= length
	var y: Vector3 = up - x * x.dot(up)
	if y.length_squared() < 1e-6:
		y = Vector3.FORWARD - x * x.dot(Vector3.FORWARD)
	y = y.normalized()
	var z: Vector3 = x.cross(y)
	box_xf(mat, Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(length, thick, width))


## Éclat de bois cassé au bout d'une pièce : deux esquilles fines.
func splinters(mat: Material, tip: Vector3, dir: Vector3, rng: RandomNumberGenerator, width: float) -> void:
	for k: int in 2:
		var side := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized()
		var d: Vector3 = (dir.normalized() + side * 0.35).normalized()
		stick(mat, tip - dir.normalized() * 0.02, tip + d * rng.randf_range(0.04, 0.12), width * rng.randf_range(0.15, 0.35), 0.008)


## Tas de gravats au sol (plan y) : plaque de débris irrégulière, morceaux de plâtre, de brique,
## de bois et de lattes, plus serrés au centre. amount ~ nombre de morceaux.
func rubble(rng: RandomNumberGenerator, center: Vector2, y: float, radius: Vector2, amount: int,
		chunk_mats: Array[Material], wood_mat: Material, bounds: Rect2 = Rect2()) -> void:
	var floor_f: Frame = floor_frame(y, true)
	var patch: PackedVector2Array = blob(center, radius * 1.1, rng, 16, 0.3)
	if bounds.has_area():
		for i: int in patch.size():
			patch[i] = patch[i].clamp(bounds.position, bounds.end)
	fan(rubble_mat(), floor_f, center, patch, 0.006)
	for i: int in amount:
		var r: float = sqrt(rng.randf()) * 0.9
		var a: float = rng.randf_range(0.0, TAU)
		var p: Vector2 = center + Vector2(cos(a) * radius.x, sin(a) * radius.y) * r
		if bounds.has_area() and not bounds.has_point(p):
			continue
		var big: float = (1.0 - r) * 0.6 + 0.4
		if rng.randf() < 0.28 and wood_mat != null:
			# Bout de planche ou de latte.
			var l: float = rng.randf_range(0.15, 0.6) * big
			var yaw: float = rng.randf_range(0.0, TAU)
			var d := Vector3(cos(yaw), rng.randf_range(-0.05, 0.25), sin(yaw)) * l
			var base := Vector3(p.x, y + 0.012, p.y)
			var lath_like: bool = rng.randf() < 0.5
			stick(wood_mat, base - d * 0.5, base + d * 0.5, 0.035 if lath_like else rng.randf_range(0.08, 0.13), 0.009 if lath_like else 0.022)
			continue
		var s := Vector3(rng.randf_range(0.03, 0.14), rng.randf_range(0.015, 0.06), rng.randf_range(0.03, 0.12)) * big
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, rng.randf_range(-0.4, 0.4))
		var pos := Vector3(p.x, y + s.y * 0.3 + (1.0 - r) * 0.04 * rng.randf(), p.y)
		var mat: Material = chunk_mats[rng.randi_range(0, chunk_mats.size() - 1)]
		mesh_at(mat, chunk(rng.randi_range(0, 3)), Transform3D(basis * Basis.from_scale(s), pos))


# ---------------------------------------------------------------------------
# Ouvertures complètes
# ---------------------------------------------------------------------------

## Abscisses des solives (le long de x) qui coupent [x0, x1].
static func joists_in(x0: float, x1: float) -> Array[float]:
	var out: Array[float] = []
	var k: int = ceili((x0 - JOIST_OFFSET) / JOIST_STEP)
	while JOIST_OFFSET + k * JOIST_STEP < x1:
		out.append(JOIST_OFFSET + k * JOIST_STEP)
		k += 1
	return out


## Trou dans un plancher vu de dessus et de dessous : planches éclatées (anneau au matériau du sol),
## coupe du plancher (planches, vide entre solives, lattis et plâtre du plafond du dessous),
## solives (entières sous un petit trou, cassées et pendantes sous un grand), planches et lattes
## qui pendent. pierce : le plafond du dessous est percé aussi (sinon fond de lattis visible).
func floor_opening(rng: RandomNumberGenerator, rect: Rect2, top_y: float, bottom_y: float, top_mat: Material,
		bottom_mat: Material, open: bool, pierce: bool) -> void:
	var dmax: float = minf(0.18, minf(rect.size.x, rect.size.y) * 0.22) if open else minf(0.05, minf(rect.size.x, rect.size.y) * 0.2)
	var j: Array[PackedVector2Array] = jagged(rect, rng, 0.01, dmax, 0.07)
	var ft: Frame = floor_frame(top_y, true)
	var c: Vector2 = rect.get_center()
	var depth: float = top_y - bottom_y
	ring(top_mat, ft, j[0], j[1], 0.004)
	var plank_t: float = clampf(0.025 / depth, 0.0, 0.3)
	if pierce:
		var fb: Frame = floor_frame(bottom_y, false)
		ring(bottom_mat, fb, j[0], j[1], 0.004)
		band([[top_mat, 0.0, plank_t], [wood_dark(), plank_t, 1.0 - 0.1], [lath(), 0.9, 1.0]], j[1], ft, 0.004, fb, 0.004, c)
		var lath_tip: PackedVector2Array = shrink(j[1], c, rng.randf_range(0.02, 0.06))
		ring(lath(), floor_frame(bottom_y + 0.02, false), j[1], lath_tip, 0.0)
	else:
		band([[top_mat, 0.0, plank_t * 2.0], [wood_dark(), plank_t * 2.0, 1.0]], j[1], ft, 0.004, floor_frame(bottom_y + 0.02, true), 0.0, c)
	var y_mid0: float = bottom_y + 0.025
	var y_mid1: float = top_y - 0.03
	for x: float in joists_in(rect.position.x + 0.04, rect.end.x - 0.04):
		if not open:
			box(wood_dark(), Vector3(x - 0.03, y_mid0, rect.position.y - 0.06), Vector3(x + 0.03, y_mid1, rect.end.y + 0.06))
			continue
		# Solive cassée : deux moignons qui pendent depuis les bords.
		for e: int in 2:
			if rng.randf() < 0.25:
				continue
			var z_edge: float = rect.position.y - 0.05 if e == 0 else rect.end.y + 0.05
			var dirz: float = 1.0 if e == 0 else -1.0
			var drop: float = rng.randf_range(0.15, 0.8)
			var l: float = rect.size.y * rng.randf_range(0.15, 0.3)
			var a := Vector3(x, (y_mid0 + y_mid1) * 0.5, z_edge)
			var dir := Vector3(rng.randf_range(-0.08, 0.08), -sin(drop), dirz * cos(drop)).normalized()
			var tip: Vector3 = a + dir * l
			stick(wood_dark(), a, tip, 0.06, y_mid1 - y_mid0, Vector3.UP)
			splinters(wood_dark(), tip, dir, rng, 0.06)
	if open:
		# Bouts de planches arrachés qui pendent dans le trou.
		for i: int in rng.randi_range(2, 5):
			var k: int = rng.randi_range(0, j[1].size() - 1)
			var p: Vector2 = j[1][k]
			var to_c: Vector2 = (c - p).normalized()
			var drop: float = rng.randf_range(0.35, 1.1)
			var a := Vector3(p.x, top_y - 0.012, p.y)
			var dir := Vector3(to_c.x * cos(drop), -sin(drop), to_c.y * cos(drop))
			var l: float = minf(rng.randf_range(0.15, 0.45), minf(rect.size.x, rect.size.y) * 0.3)
			stick(top_mat, a - dir * 0.05, a + dir * l, rng.randf_range(0.08, 0.13), 0.022, Vector3.UP)
			splinters(top_mat, a + dir * l, dir, rng, 0.1)
		if pierce:
			hanging_laths(rng, j[1], c, bottom_y + 0.01, rng.randi_range(3, 7))


## Lattes du plafond qui pendent du bord d'un trou.
func hanging_laths(rng: RandomNumberGenerator, contour: PackedVector2Array, c: Vector2, y: float, count: int) -> void:
	for i: int in count:
		var p: Vector2 = contour[rng.randi_range(0, contour.size() - 1)]
		var to_c: Vector2 = (c - p).normalized()
		var drop: float = rng.randf_range(0.6, 1.4)
		var dir := Vector3(to_c.x * cos(drop), -sin(drop), to_c.y * cos(drop))
		var a := Vector3(p.x, y, p.y)
		stick(lath(), a - dir * 0.03, a + dir * rng.randf_range(0.15, 0.6) * maxf(sin(drop), 0.6), 0.035, 0.008)


## Trou dans un plafond vu d'en dessous : plâtre éclaté, lattis qui dépasse, lattes pendantes.
func ceiling_opening(rng: RandomNumberGenerator, rect: Rect2, ceil_y: float, ceil_mat: Material, hang: bool = true) -> void:
	var dmax: float = minf(0.16, minf(rect.size.x, rect.size.y) * 0.25)
	var j: Array[PackedVector2Array] = jagged(rect, rng, 0.01, dmax, 0.07)
	var c: Vector2 = rect.get_center()
	var fb: Frame = floor_frame(ceil_y, false)
	ring(ceil_mat, fb, j[0], j[1], 0.004)
	band([[ceil_mat, 0.0, 0.6], [lath(), 0.6, 1.0]], j[1], fb, 0.004, floor_frame(ceil_y + 0.03, false), 0.0, c)
	var tip: PackedVector2Array = shrink(j[1], c, rng.randf_range(0.02, 0.07))
	ring(lath(), floor_frame(ceil_y + 0.02, false), j[1], tip, 0.0)
	var n_hang: int = rng.randi_range(2, 6)
	if hang:
		hanging_laths(rng, tip, c, ceil_y + 0.01, n_hang)


## Cavité au-dessus d'un trou de plafond (permanente : sans elle on verrait la pièce du dessus par
## le dos du plancher). attic : comble (plancher du grenier autour du trou) ; sinon plancher du
## dessus vu de dessous, à top_y. room : pièce (pour borner le plancher du grenier).
func ceiling_cavity(rect: Rect2, ceil_y: float, top_y: float, attic: bool, room: Rect2, joists: bool = true) -> void:
	var h: float = 0.18 if attic else top_y - ceil_y
	var y1: float = ceil_y + h
	var x0: float = rect.position.x
	var x1: float = rect.end.x
	var z0: float = rect.position.y
	var z1: float = rect.end.y
	var dk: Material = wood_dark()
	quad(dk, Vector3(x0, ceil_y, z0), Vector3(x1, ceil_y, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.BACK)
	quad(dk, Vector3(x0, ceil_y, z1), Vector3(x1, ceil_y, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.FORWARD)
	quad(dk, Vector3(x0, ceil_y, z0), Vector3(x0, ceil_y, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3.RIGHT)
	quad(dk, Vector3(x1, ceil_y, z0), Vector3(x1, ceil_y, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3.LEFT)
	var xs: Array[float] = []
	if joists:
		xs = joists_in(x0 + 0.03, x1 - 0.03)
	for x: float in xs:
		box(dk, Vector3(x - 0.03, ceil_y + 0.03, z0 - 0.02), Vector3(x + 0.03, y1 - (0.0 if attic else 0.02), z1 + 0.02))
	if not attic:
		quad(wood(), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.DOWN)
		return
	# Plancher du grenier autour du trou (le dessus du plafond n'est pas maillé ailleurs).
	var area: Rect2 = rect.grow(1.6).intersection(room)
	for r: Rect2 in RectOps.subtract_all([area], [rect]):
		quad(wood(), Vector3(r.position.x, y1, r.position.y), Vector3(r.end.x, y1, r.position.y),
			Vector3(r.end.x, y1, r.end.y), Vector3(r.position.x, y1, r.end.y), Vector3.UP)
