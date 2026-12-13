class_name PMSdfField
extends RefCounted
## Champ de distance signée du corps soudé (phase 3) : les primitives d'un PMBodySpec deviennent des
## éléments (cônes-capsules à rayon variable le long des tubes, ellipsoïdes), réunis par union douce
## (rayon de raccord par primitive) puis creusés par soustraction douce (Prim.op = SUBTRACT).
## Les primitives trop fines pour la grille (griffes, dents, lambeaux) et les yeux restent à part.
## d < 0 dedans, d > 0 dehors ; le gradient pointe vers l'extérieur.

const Prim := PMBodySpec.Prim
const FAR := 1.0e9


## Un élément du champ. Les constantes du cône-capsule (formule d'Inigo Quilez) sont précalculées.
class Elem:
	var type: int = 0            ## 0 cône-capsule, 1 ellipsoïde
	var op: int = 0               ## PMBodySpec.Prim.Op
	var prim: int = 0            ## indice de la primitive d'origine (union dure entre ses segments)
	var a: Vector3               ## cône : départ ; ellipsoïde : centre
	var b: Vector3
	var ra: float = 0.0
	var rb: float = 0.0
	var ba: Vector3
	var l2: float = 0.0
	var rr: float = 0.0
	var a2: float = 0.0
	var il2: float = 0.0
	var sphere: bool = false     ## une extrémité contient l'autre : sphère de la plus grande
	var elliptic: bool = false   ## section aplatie : distance calculée dans un repère étiré
	var ax_t: Vector3
	var ax_n: Vector3
	var ax_b: Vector3
	var inv_ex: float = 1.0
	var inv_ey: float = 1.0
	var ell_min: float = 1.0
	var inv: Basis               ## ellipsoïde : espace monde -> sphère unité
	var radii: Vector3 = Vector3.ONE
	var k: float = 0.0           ## rayon de raccord
	var bone: int = 0
	var bone2: int = -1
	var w2: float = 0.0
	var col_a: Color = Color.WHITE
	var col_b: Color = Color.WHITE
	var mask: float = 1.0
	var wet: float = 0.0         ## 1 si l'os est une bouche ou une mâchoire
	var box: AABB                ## boîte englobante, gonflée du rayon de raccord


var elems: Array[Elem] = []
var pieces: Array[Prim] = []    ## maillées à part (rigides), dans la surface de peau
var eyes: Array[Prim] = []      ## surface 1
var cell: float = 0.02          ## taille de cellule choisie pour la grille
var bounds: AABB = AABB()
## Bruit de déplacement à 2 échelles (phase 4, PMSculpt) : appliqué dans eval() seulement près de
## la surface (|d| < noise_band). Amplitudes bornées par PMSculptTuning (reste ≈ Lipschitz 1).
var noise_amp: Vector2 = Vector2.ZERO
var noise_freq: Vector2 = Vector2.ONE
var noise_warp: float = 0.0
var noise_offset: Vector3 = Vector3.ZERO
var noise_band: float = 0.0


static func from_spec(spec: PMBodySpec, t: PMMeshTuning) -> PMSdfField:
	var f := PMSdfField.new()
	f.cell = _cell_size(spec, t)
	var thin: float = t.thin_cells * f.cell
	var unions: Array[Elem] = []
	var subs: Array[Elem] = []
	for i: int in spec.prims.size():
		var pr: Prim = spec.prims[i]
		if pr.surface == 1:
			f.eyes.append(pr)
			continue
		if pr.detached or (pr.op == Prim.Op.UNION and not pr.weld and _thickness(pr) < thin):
			f.pieces.append(pr)
			continue
		var out: Array[Elem] = subs if pr.op == Prim.Op.SUBTRACT else unions
		if pr.type == Prim.Type.TUBE:
			_add_tube(spec, pr, i, t, out)
		else:
			_add_ellipsoid(f, spec, pr, i, t, out)
	# Unions d'abord, soustractions ensuite : eval() replie les éléments dans cet ordre.
	f.elems = unions
	f.elems.append_array(subs)
	var first: bool = true
	for e: Elem in unions:
		f.bounds = e.box if first else f.bounds.merge(e.box)
		first = false
	if spec.noise_amp.x + spec.noise_amp.y > 0.0 and spec.noise_freq.x > 0.0 and spec.noise_freq.y > 0.0:
		f.noise_amp = spec.noise_amp
		f.noise_freq = spec.noise_freq
		f.noise_warp = spec.noise_warp
		f.noise_offset = spec.noise_offset
		# Bande : au-delà, le bruit ne peut pas changer le signe ; marge pour les arêtes de grille.
		f.noise_band = 2.0 * (spec.noise_amp.x + spec.noise_amp.y) + 3.0 * maxf(f.cell, t.cell_max)
	return f


## Taille de cellule : surface visible estimée / triangles visés, bornée.
static func _cell_size(spec: PMBodySpec, t: PMMeshTuning) -> float:
	var area: float = 0.0
	for pr: Prim in spec.prims:
		if pr.surface == 1 or pr.op != Prim.Op.UNION:
			continue
		if pr.type == Prim.Type.TUBE:
			var e: float = (pr.ellipse.x + pr.ellipse.y) * 0.5
			for k: int in pr.points.size() - 1:
				var l: float = pr.points[k].distance_to(pr.points[k + 1])
				area += PI * (pr.radii[k] + pr.radii[k + 1]) * e * l
		else:
			var r: Vector3 = _axis_lengths(pr.axes)
			area += 4.0 * PI * pow((pow(r.x * r.y, 1.6) + pow(r.x * r.z, 1.6) + pow(r.y * r.z, 1.6)) / 3.0, 1.0 / 1.6)
	area *= t.visible_area_ratio
	var h: float = sqrt(maxf(area, 1e-6) * t.triangles_per_cell_area / float(maxi(t.target_triangles, 100)))
	return clampf(h, t.cell_min, t.cell_max)


## Épaisseur utile d'une primitive (rayon max × plus petit aplatissement).
static func _thickness(pr: Prim) -> float:
	if pr.type == Prim.Type.ELLIPSOID:
		var r: Vector3 = _axis_lengths(pr.axes)
		return minf(r.x, minf(r.y, r.z))
	var m: float = 0.0
	for r: float in pr.radii:
		m = maxf(m, r)
	return m * minf(pr.ellipse.x, pr.ellipse.y)


static func _axis_lengths(axes: Basis) -> Vector3:
	return Vector3(axes.x.length(), axes.y.length(), axes.z.length())


static func _blend(pr: Prim, mean_r: float, t: PMMeshTuning) -> float:
	if pr.blend >= 0.0:
		return pr.blend
	var ratio: float = t.blend_ratio if pr.mask >= 0.5 else t.keratin_blend_ratio
	return clampf(ratio * mean_r, minf(t.blend_min, mean_r * 0.5), t.blend_max)


static func _is_wet(spec: PMBodySpec, bone: int) -> float:
	if bone < 0 or bone >= spec.kinds.size():
		return 0.0
	var kind: int = spec.kinds[bone]
	return 1.0 if kind == PMBodySpec.Kind.MOUTH or kind == PMBodySpec.Kind.JAW else 0.0


static func _add_tube(spec: PMBodySpec, pr: Prim, index: int, t: PMMeshTuning, out: Array[Elem]) -> void:
	var pts: PackedVector3Array = pr.points
	var n: int = pts.size()
	if n < 2:
		return
	var sub: int = maxi(pr.subdivisions if pr.subdivisions > 0 else t.tube_subdivisions, 1)
	var total: int = (n - 1) * sub
	var mean_r: float = 0.0
	for r: float in pr.radii:
		mean_r += r
	mean_r /= float(pr.radii.size())
	var k: float = _blend(pr, mean_r * (pr.ellipse.x + pr.ellipse.y) * 0.5, t)
	var elliptic: bool = absf(pr.ellipse.x - 1.0) > 0.02 or absf(pr.ellipse.y - 1.0) > 0.02
	var normal: Vector3 = pr.up
	var j: int = 0
	for s: int in n - 1:
		var p0: Vector3 = pts[maxi(s - 1, 0)]
		var p3: Vector3 = pts[mini(s + 2, n - 1)]
		for q: int in sub:
			var u0: float = float(q) / float(sub)
			var u1: float = float(q + 1) / float(sub)
			var e := Elem.new()
			e.op = pr.op
			e.prim = index
			e.a = PMMeshBuilder._catmull(p0, pts[s], pts[s + 1], p3, u0)
			e.b = PMMeshBuilder._catmull(p0, pts[s], pts[s + 1], p3, u1)
			e.ra = lerpf(pr.radii[s], pr.radii[s + 1], u0)
			e.rb = lerpf(pr.radii[s], pr.radii[s + 1], u1)
			e.k = k
			e.bone = pr.seg_bones[s]
			e.col_a = pr.color_a.lerp(pr.color_b, float(j) / float(total))
			e.col_b = pr.color_a.lerp(pr.color_b, float(j + 1) / float(total))
			e.mask = pr.mask
			e.wet = _is_wet(spec, e.bone)
			_prepare_cone(e)
			if elliptic:
				# Repère transporté le long du tube (comme les anneaux historiques) : la section
				# aplatie ne vrille pas d'un segment à l'autre.
				var tg: Vector3 = e.ba.normalized() if e.l2 > 1e-12 else Vector3.UP
				normal = normal - tg * normal.dot(tg)
				if normal.length_squared() < 1e-8:
					normal = PMBodySpec.frame_for(tg).z
				normal = normal.normalized()
				e.elliptic = true
				e.ax_t = tg
				e.ax_n = normal
				e.ax_b = tg.cross(normal)
				e.inv_ex = 1.0 / maxf(pr.ellipse.x, 0.05)
				e.inv_ey = 1.0 / maxf(pr.ellipse.y, 0.05)
				e.ell_min = minf(pr.ellipse.x, pr.ellipse.y)
			var grow: float = maxf(e.ra, e.rb) * maxf(maxf(pr.ellipse.x, pr.ellipse.y), 1.0) + k
			e.box = AABB(e.a, Vector3.ZERO).expand(e.b).grow(grow)
			out.append(e)
			j += 1


static func _prepare_cone(e: Elem) -> void:
	e.ba = e.b - e.a
	e.l2 = e.ba.dot(e.ba)
	e.rr = e.ra - e.rb
	e.a2 = e.l2 - e.rr * e.rr
	if e.l2 < 1e-12 or e.a2 < 1e-10:
		# Segment nul ou une sphère contient l'autre : sphère de la plus grande extrémité.
		e.sphere = true
		if e.rb > e.ra:
			e.a = e.b
			e.ra = e.rb
		return
	e.il2 = 1.0 / e.l2


static func _add_ellipsoid(f: PMSdfField, spec: PMBodySpec, pr: Prim, index: int, t: PMMeshTuning, out: Array[Elem]) -> void:
	var r: Vector3 = _axis_lengths(pr.axes)
	if minf(r.x, minf(r.y, r.z)) < 1e-6:
		f.pieces.append(pr)
		return
	var e := Elem.new()
	e.type = 1
	e.op = pr.op
	e.prim = index
	e.a = pr.points[0]
	e.inv = pr.axes.inverse()
	e.radii = r
	e.k = _blend(pr, (r.x + r.y + r.z) / 3.0, t)
	e.bone = pr.seg_bones[0]
	if pr.blend_bone >= 0:
		e.bone2 = pr.blend_bone
		e.w2 = 0.5
	e.col_a = pr.color_a
	e.col_b = pr.color_a
	e.mask = pr.mask
	e.wet = _is_wet(spec, e.bone)
	# Demi-étendue sur chaque axe du monde : norme de la ligne correspondante des axes.
	var ext := Vector3(Vector3(pr.axes.x.x, pr.axes.y.x, pr.axes.z.x).length(),
			Vector3(pr.axes.x.y, pr.axes.y.y, pr.axes.z.y).length(),
			Vector3(pr.axes.x.z, pr.axes.y.z, pr.axes.z.z).length())
	e.box = AABB(e.a - ext, ext * 2.0).grow(e.k)
	out.append(e)


## Distance (approchée, Lipschitz ≤ 1) d'un point à un élément seul.
func dist(e: Elem, p: Vector3) -> float:
	if e.type == 1:
		var u: Vector3 = e.inv * (p - e.a)
		var k0: float = u.length()
		var k1: float = (u / e.radii).length()
		if k1 < 1e-9:
			return -minf(e.radii.x, minf(e.radii.y, e.radii.z))
		return k0 * (k0 - 1.0) / k1
	var q: Vector3 = p
	if e.elliptic:
		var d0: Vector3 = p - e.a
		q = e.a + e.ax_t * d0.dot(e.ax_t) + e.ax_n * (d0.dot(e.ax_n) * e.inv_ey) + e.ax_b * (d0.dot(e.ax_b) * e.inv_ex)
	var dc: float = _cone(e, q)
	return dc * e.ell_min if e.elliptic else dc


## Cône-capsule entre deux sphères (a, ra) et (b, rb).
static func _cone(e: Elem, p: Vector3) -> float:
	var pa: Vector3 = p - e.a
	if e.sphere:
		return pa.length() - e.ra
	var y: float = pa.dot(e.ba)
	var z: float = y - e.l2
	var w: Vector3 = pa * e.l2 - e.ba * y
	var x2: float = w.dot(w)
	var y2: float = y * y * e.l2
	var z2: float = z * z * e.l2
	var k: float = signf(e.rr) * e.rr * e.rr * x2
	if signf(z) * e.a2 * z2 > k:
		return sqrt(x2 + z2) * e.il2 - e.rb
	if signf(y) * e.a2 * y2 < k:
		return sqrt(x2 + y2) * e.il2 - e.ra
	return (sqrt(x2 * e.a2 * e.il2) + y * e.rr) * e.il2 - e.ra


## Position le long de l'élément (0 = départ, 1 = fin), pour la couleur.
func param(e: Elem, p: Vector3) -> float:
	if e.type == 1 or e.sphere:
		return 0.0
	return clampf((p - e.a).dot(e.ba) * e.il2, 0.0, 1.0)


## Valeur du champ en p, avec seulement les éléments listés (indices croissants : unions groupées
## par primitive, puis soustractions).
func eval(p: Vector3, list: PackedInt32Array) -> float:
	var d: float = FAR
	var cur: float = FAR
	var cur_prim: int = -1
	var cur_k: float = 0.0
	var cur_op: int = Prim.Op.UNION
	for i: int in list:
		var e: Elem = elems[i]
		var di: float = dist(e, p)
		if e.prim == cur_prim:
			cur = minf(cur, di)
			continue
		if cur_prim >= 0:
			d = _fold(d, cur, cur_k, cur_op)
		cur_prim = e.prim
		cur = di
		cur_k = e.k
		cur_op = e.op
	if cur_prim >= 0:
		d = _fold(d, cur, cur_k, cur_op)
	if noise_band > 0.0 and absf(d) < noise_band:
		d += displacement(p)
	return d


## Bruit de déplacement : gyroïde à 2 échelles (grande bosse, grain fin) dans un domaine déformé
## (domain warp), valeurs dans ±(noise_amp.x + noise_amp.y). Bon marché : 15 sinus/cosinus.
func displacement(p: Vector3) -> float:
	var q: Vector3 = p + noise_offset
	var wf: float = noise_freq.x * 0.5
	var w := Vector3(sin(q.z * wf + 1.3), sin(q.x * wf + 2.1), sin(q.y * wf + 0.7)) * noise_warp
	var q1: Vector3 = q * noise_freq.x + w
	var q2: Vector3 = q * noise_freq.y + w * 0.5 + Vector3(1.7, 4.2, 2.9)
	return noise_amp.x * _gyroid(q1) + noise_amp.y * _gyroid(q2)


## Gyroïde normalisée dans [-1, 1].
static func _gyroid(q: Vector3) -> float:
	return (sin(q.x) * cos(q.y) + sin(q.y) * cos(q.z) + sin(q.z) * cos(q.x)) / 1.5


static func _fold(d: float, di: float, k: float, op: int) -> float:
	if op == Prim.Op.SUBTRACT:
		return -smin(-d, di, k)
	return smin(d, di, k)


## Minimum doux polynomial (raccord de rayon k ; k = 0 : minimum dur).
static func smin(a: float, b: float, k: float) -> float:
	if k <= 0.0:
		return minf(a, b)
	var h: float = maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25
