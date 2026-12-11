class_name OpeningMesh
extends RefCounted
## Constructeur de maillages des ouvertures (battants, chambranles, fenêtres, quincaillerie) :
## une surface par matériau, normales lissées quand on les donne (moulures, tournages), UV en
## mètres dans le repère de l'objet (les textures suivent un battant qui tourne, contrairement
## aux matériaux triplanaires monde), fil du bois réglable (`grain` : axe local qui porte U).
## UV2 : coordonnées normalisées données par l'appelant (vitres), sinon UV.
## Une transformation courante (`xf`) s'applique à tout ce qu'on ajoute (sous-assemblages).
## Les maillages finis sont partagés par toutes les maisons : OpeningMesh.cached(clé, fabrique).

var xf := Transform3D.IDENTITY

var _tools: Dictionary = {} ## Material -> SurfaceTool
var _order: Array[Material] = []

static var _cache: Dictionary = {} ## String -> ArrayMesh


## Maillage partagé : construit une fois par make.call() -> ArrayMesh, puis réutilisé.
static func cached(key: String, make: Callable) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var m: ArrayMesh = make.call()
	_cache[key] = m
	return m


static func cache_size() -> int:
	return _cache.size()


func is_empty() -> bool:
	return _order.is_empty()


## Triangle avec normales et UV par sommet (repère local de l'objet, avant xf).
func tri_full(mat: Material, p: Array[Vector3], n: Array[Vector3], uv: Array[Vector2], uv2: Array[Vector2] = []) -> void:
	var st: SurfaceTool = _tool(mat)
	# Godot : face avant en sens horaire vue de devant.
	var face: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
	var front: bool = face.dot(n[0] + n[1] + n[2]) <= 0.0
	# Transformation miroir (déterminant négatif) : l'ordre des sommets s'inverse.
	if xf.basis.determinant() < 0.0:
		front = not front
	var order := PackedInt32Array([0, 1, 2]) if front else PackedInt32Array([0, 2, 1])
	var nb: Basis = xf.basis.inverse().transposed()
	for i: int in order:
		st.set_normal((nb * n[i]).normalized())
		st.set_uv(uv[i])
		st.set_uv2(uv2[i] if not uv2.is_empty() else uv[i])
		st.add_vertex(xf * p[i])


## Quadrilatère plan (a, b, c, d dans l'ordre du tour), normale n, UV projetées (fil = grain).
func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, grain: Vector3 = Vector3.RIGHT,
		uv2: Array[Vector2] = []) -> void:
	if (b - a).cross(c - a).length_squared() < 1e-12 and (c - a).cross(d - a).length_squared() < 1e-12:
		return
	var uvs: Array[Vector2] = [project_uv(a, n, grain), project_uv(b, n, grain), project_uv(c, n, grain), project_uv(d, n, grain)]
	var u2: Array[Vector2] = uv2 if uv2.size() == 4 else uvs
	tri_full(mat, [a, b, c], [n, n, n], [uvs[0], uvs[1], uvs[2]], [u2[0], u2[1], u2[2]])
	tri_full(mat, [a, c, d], [n, n, n], [uvs[0], uvs[2], uvs[3]], [u2[0], u2[2], u2[3]])


## Boîte alignée sur les axes locaux, entre deux coins.
func box(mat: Material, lo: Vector3, hi: Vector3, grain: Vector3 = Vector3.RIGHT) -> void:
	var a: Vector3 = lo.min(hi)
	var b: Vector3 = lo.max(hi)
	if b.x - a.x < 1e-5 or b.y - a.y < 1e-5 or b.z - a.z < 1e-5:
		return
	box_xf(mat, Transform3D(Basis.IDENTITY, (a + b) * 0.5), b - a, grain)


## Boîte quelconque : transformation de son centre et taille. Faces omises : masque de bits
## (1 +x, 2 -x, 4 +y, 8 -y, 16 +z, 32 -z).
func box_xf(mat: Material, t: Transform3D, size: Vector3, grain: Vector3 = Vector3.RIGHT, skip: int = 0) -> void:
	var h: Vector3 = size * 0.5
	var c: Array[Vector3] = []
	for i: int in 8:
		c.append(t * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	var bx: Vector3 = t.basis.x.normalized()
	var by: Vector3 = t.basis.y.normalized()
	var bz: Vector3 = t.basis.z.normalized()
	var g: Vector3 = (t.basis * grain).normalized()
	if not skip & 1:
		quad(mat, c[1], c[3], c[7], c[5], bx, g)
	if not skip & 2:
		quad(mat, c[0], c[4], c[6], c[2], -bx, g)
	if not skip & 4:
		quad(mat, c[2], c[6], c[7], c[3], by, g)
	if not skip & 8:
		quad(mat, c[0], c[1], c[5], c[4], -by, g)
	if not skip & 16:
		quad(mat, c[4], c[5], c[7], c[6], bz, g)
	if not skip & 32:
		quad(mat, c[0], c[2], c[3], c[1], -bz, g)


## Tronc de pyramide (plate-bande d'un panneau) : base rectangulaire (centre c, demi-tailles hx,
## hy) dans le plan z = z0, dessus réduit de inset à z1. Faces latérales et dessus.
func raised(mat: Material, c: Vector2, hx: float, hy: float, inset: float, z0: float, z1: float, grain: Vector3) -> void:
	var s: float = signf(z1 - z0)
	var b: Array[Vector3] = [Vector3(c.x - hx, c.y - hy, z0), Vector3(c.x + hx, c.y - hy, z0), Vector3(c.x + hx, c.y + hy, z0), Vector3(c.x - hx, c.y + hy, z0)]
	var ix: float = minf(inset, hx * 0.8)
	var iy: float = minf(inset, hy * 0.8)
	var t: Array[Vector3] = [Vector3(c.x - hx + ix, c.y - hy + iy, z1), Vector3(c.x + hx - ix, c.y - hy + iy, z1), Vector3(c.x + hx - ix, c.y + hy - iy, z1), Vector3(c.x - hx + ix, c.y + hy - iy, z1)]
	for i: int in 4:
		var j: int = (i + 1) % 4
		var n: Vector3 = (b[j] - b[i]).cross(t[i] - b[i]).normalized()
		if n.z * s < 0.0:
			n = -n
		quad(mat, b[i], b[j], t[j], t[i], n, grain)
	quad(mat, t[0], t[1], t[2], t[3], Vector3(0, 0, s), grain)


## Extrusion d'un profil 2D (s, d) le long d'un cadre rectangulaire mitré : s s'éloigne de
## l'ouverture (largeur w, hauteur h, bas en y = 0), d sort du plan z = 0 vers +z. sides :
## 1 gauche, 2 haut, 4 droite, 8 bas (cadre fermé : 15). Normales lissées sur les courbes.
func frame_profile(mat: Material, w: float, h: float, profile: PackedVector2Array, sides: int) -> void:
	var n2: PackedVector2Array = profile_normals(profile)
	var arc: PackedFloat32Array = PackedFloat32Array([0.0])
	for k: int in range(1, profile.size()):
		arc.append(arc[k - 1] + profile[k].distance_to(profile[k - 1]))
	var hw: float = w * 0.5
	for side: int in 4:
		if not sides & (1 << side):
			continue
		var sdir: Vector3 = _side_dir(side)
		for k: int in profile.size() - 1:
			var pa: Vector2 = profile[k]
			var pb: Vector2 = profile[k + 1]
			if pa.is_equal_approx(pb):
				continue
			var na: Vector2 = n2[k * 2]
			var nb: Vector2 = n2[k * 2 + 1]
			var ea: Array[Vector3] = _frame_ends(side, pa.x, pa.y, hw, h, sides)
			var eb: Array[Vector3] = _frame_ends(side, pb.x, pb.y, hw, h, sides)
			var nva := (sdir * na.x + Vector3.BACK * na.y).normalized()
			var nvb := (sdir * nb.x + Vector3.BACK * nb.y).normalized()
			var along: Vector3 = (ea[1] - ea[0]).normalized()
			# U le long de la moulure (fil du bois), V le long du profil.
			var uv: Array[Vector2] = [Vector2(ea[0].dot(along), arc[k]), Vector2(ea[1].dot(along), arc[k]),
				Vector2(eb[1].dot(along), arc[k + 1]), Vector2(eb[0].dot(along), arc[k + 1])]
			tri_full(mat, [ea[0], ea[1], eb[1]], [nva, nva, nvb], [uv[0], uv[1], uv[2]])
			tri_full(mat, [ea[0], eb[1], eb[0]], [nva, nvb, nvb], [uv[0], uv[2], uv[3]])
	# Bouts libres (bas des montants d'un cadre ouvert) : fermés par le profil.
	for side: int in [0, 2]:
		if not sides & (1 << side) or sides & 8:
			continue
		var sdir: Vector3 = _side_dir(side)
		var pts: Array[Vector3] = []
		var c := Vector3.ZERO
		for p: Vector2 in profile:
			var q := Vector3(sdir.x * (hw + p.x), 0.0, p.y)
			pts.append(q)
			c += q
		c /= float(pts.size())
		c.z *= 0.5
		for k: int in pts.size() - 1:
			tri_full(mat, [c, pts[k], pts[k + 1]], [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN],
				[Vector2(c.x, c.z), Vector2(pts[k].x, pts[k].z), Vector2(pts[k + 1].x, pts[k + 1].z)])


## Tournage autour de l'axe local Y : profil (rayon, hauteur), segs segments ; normales lissées.
## Les bouts de rayon nul ferment la pièce. t : transformation locale de la pièce.
func lathe(mat: Material, profile: PackedVector2Array, segs: int, t: Transform3D = Transform3D.IDENTITY) -> void:
	var n2: PackedVector2Array = PackedVector2Array()
	for k: int in profile.size():
		var a: Vector2 = profile[maxi(k - 1, 0)]
		var b: Vector2 = profile[mini(k + 1, profile.size() - 1)]
		var d: Vector2 = (b - a).normalized()
		n2.append(Vector2(d.y, -d.x))
	var saved: Transform3D = xf
	xf = xf * t
	for i: int in segs:
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0 := Vector3(cos(a0), 0.0, sin(a0))
		var c1 := Vector3(cos(a1), 0.0, sin(a1))
		for k: int in profile.size() - 1:
			var pa: Vector2 = profile[k]
			var pb: Vector2 = profile[k + 1]
			var p: Array[Vector3] = [c0 * pa.x + Vector3.UP * pa.y, c1 * pa.x + Vector3.UP * pa.y, c1 * pb.x + Vector3.UP * pb.y, c0 * pb.x + Vector3.UP * pb.y]
			var n: Array[Vector3] = [(c0 * n2[k].x + Vector3.UP * n2[k].y).normalized(), (c1 * n2[k].x + Vector3.UP * n2[k].y).normalized(),
				(c1 * n2[k + 1].x + Vector3.UP * n2[k + 1].y).normalized(), (c0 * n2[k + 1].x + Vector3.UP * n2[k + 1].y).normalized()]
			var uv: Array[Vector2] = [Vector2(a0 * pa.x, pa.y), Vector2(a1 * pa.x, pa.y), Vector2(a1 * pb.x, pb.y), Vector2(a0 * pb.x, pb.y)]
			if pa.x > 1e-5 or pb.x > 1e-5:
				tri_full(mat, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [uv[0], uv[1], uv[2]])
				tri_full(mat, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [uv[0], uv[2], uv[3]])
	xf = saved


## Cylindre d'axe local Y (de y0 à y1), fermé.
func cylinder(mat: Material, r: float, y0: float, y1: float, segs: int, t: Transform3D = Transform3D.IDENTITY) -> void:
	lathe(mat, PackedVector2Array([Vector2(0.0, y0), Vector2(r, y0), Vector2(r, y0 + 0.0001), Vector2(r, y1 - 0.0001), Vector2(r, y1), Vector2(0.0, y1)]), segs, t)


## Polygone plan convexe ou étoilé depuis son premier point (éventail), normale n.
func fan(mat: Material, pts: Array[Vector3], n: Vector3, uv2: Array[Vector2] = []) -> void:
	for k: int in range(1, pts.size() - 1):
		var uv: Array[Vector2] = [project_uv(pts[0], n, Vector3.RIGHT), project_uv(pts[k], n, Vector3.RIGHT), project_uv(pts[k + 1], n, Vector3.RIGHT)]
		var u2: Array[Vector2] = uv
		if uv2.size() == pts.size():
			u2 = [uv2[0], uv2[k], uv2[k + 1]]
		tri_full(mat, [pts[0], pts[k], pts[k + 1]], [n, n, n], uv, u2)


## Grille de sommets (lignes de points) avec normales par sommet : tissus, surfaces courbes.
## Deux faces si double (dos décalé de thickness le long de -normale).
func grid(mat: Material, rows: Array[PackedVector3Array], normals: Array[PackedVector3Array], uvs: Array[PackedVector2Array],
		double: bool, thickness: float = 0.002) -> void:
	for j: int in rows.size() - 1:
		for i: int in rows[j].size() - 1:
			var p: Array[Vector3] = [rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]]
			var n: Array[Vector3] = [normals[j][i], normals[j][i + 1], normals[j + 1][i + 1], normals[j + 1][i]]
			var uv: Array[Vector2] = [uvs[j][i], uvs[j][i + 1], uvs[j + 1][i + 1], uvs[j + 1][i]]
			tri_full(mat, [p[0], p[1], p[2]], [n[0], n[1], n[2]], [uv[0], uv[1], uv[2]])
			tri_full(mat, [p[0], p[2], p[3]], [n[0], n[2], n[3]], [uv[0], uv[2], uv[3]])
			if double:
				var q: Array[Vector3] = []
				var m: Array[Vector3] = []
				for k: int in 4:
					q.append(p[k] - n[k] * thickness)
					m.append(-n[k])
				tri_full(mat, [q[0], q[2], q[1]], [m[0], m[2], m[1]], [uv[0], uv[2], uv[1]])
				tri_full(mat, [q[0], q[3], q[2]], [m[0], m[3], m[2]], [uv[0], uv[3], uv[2]])


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat: Material in _order:
		var st: SurfaceTool = _tools[mat]
		st.index()
		st.generate_tangents()
		var arrays: Array = st.commit_to_arrays()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


## UV d'un point : projection sur le plan de normale n, U le long du fil (grain).
static func project_uv(p: Vector3, n: Vector3, grain: Vector3) -> Vector2:
	var g: Vector3 = grain - n * grain.dot(n)
	if g.length_squared() < 1e-6:
		g = Vector3.UP - n * n.y if absf(n.y) < 0.9 else Vector3.RIGHT - n * n.x
	g = g.normalized()
	var v: Vector3 = n.cross(g).normalized()
	return Vector2(p.dot(g), p.dot(v))


## Normales 2D (vers l'extérieur du profil) au début et à la fin de chaque segment ; lissées
## entre deux segments presque alignés (< 40°), vives sinon.
static func profile_normals(profile: PackedVector2Array) -> PackedVector2Array:
	# Le profil part du bord de l'ouverture (s petit, d = 0), monte, s'éloigne et redescend :
	# la normale sortante est la normale à gauche du segment.
	var seg: PackedVector2Array = PackedVector2Array()
	for k: int in profile.size() - 1:
		var d: Vector2 = (profile[k + 1] - profile[k]).normalized()
		seg.append(Vector2(-d.y, d.x))
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in seg.size():
		var na: Vector2 = seg[k]
		var nb: Vector2 = seg[k]
		if k > 0 and seg[k - 1].dot(seg[k]) > 0.77:
			na = (seg[k - 1] + seg[k]).normalized()
		if k < seg.size() - 1 and seg[k + 1].dot(seg[k]) > 0.77:
			nb = (seg[k + 1] + seg[k]).normalized()
		out.append(na)
		out.append(nb)
	return out


## Direction « s » (en s'éloignant de l'ouverture) d'un côté du cadre.
static func _side_dir(side: int) -> Vector3:
	match side:
		0:
			return Vector3(-1, 0, 0)
		1:
			return Vector3(0, 1, 0)
		2:
			return Vector3(1, 0, 0)
	return Vector3(0, -1, 0)


## Deux bouts (début, fin) de l'arête du profil au point (s, d) sur un côté du cadre (mitres).
static func _frame_ends(side: int, s: float, d: float, hw: float, h: float, sides: int) -> Array[Vector3]:
	var bottom_closed: bool = (sides & 8) != 0
	var y0: float = -s if bottom_closed else 0.0
	var top_open: bool = (sides & 2) == 0
	var y1: float = h if top_open else h + s
	match side:
		0:
			return [Vector3(-hw - s, y0, d), Vector3(-hw - s, y1, d)]
		1:
			return [Vector3(-hw - s, h + s, d), Vector3(hw + s, h + s, d)]
		2:
			return [Vector3(hw + s, y1, d), Vector3(hw + s, y0, d)]
	return [Vector3(hw + s, -s, d), Vector3(-hw - s, -s, d)]


func _tool(mat: Material) -> SurfaceTool:
	if _tools.has(mat):
		return _tools[mat]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tools[mat] = st
	_order.append(mat)
	return st
